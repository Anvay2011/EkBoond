/*
 * ============================================================================
 *  Ek Boond — Weed-Sensing Sprayer Module  [AP MODE + LIVE OVERLAY]
 *  XIAO ESP32-S3 Sense + Edge Impulse FOMO + L298N + 12V solenoid
 * ============================================================================
 *
 *  HOW TO USE
 *    1. Upload (Board: XIAO_ESP32S3, PSRAM: OPI PSRAM, Partition: Huge APP)
 *    2. On your laptop, join WiFi  "EkBoond-Cam"  password  "CHANGE_ME_PASSWORD"
 *       (It will say "no internet" — stay connected anyway.)
 *    3. Open  http://192.168.4.1
 *
 *    The XIAO makes its OWN hotspot, so no phone and no router is needed.
 *    This also avoids the 5 GHz problem — phone hotspots often default to
 *    5 GHz, which the ESP32-S3 cannot see at all.
 *
 *  OVERLAY KEY
 *    Yellow vertical lines  = ROI boundaries (centre third)
 *    Green box              = weed OUTSIDE the ROI (no spray)
 *    Red box + red border   = weed INSIDE the ROI (SPRAYING)
 *
 *  WIRING
 *    L298N IN1   -> XIAO D1  (GPIO2)
 *    L298N IN2   -> XIAO D2  (GPIO3)
 *    L298N ENA   -> jumper ON
 *    L298N 5V    -> XIAO 5V pin      <-- NEVER the 3V3 pin
 *    L298N GND   -> XIAO GND         <-- COMMON GROUND IS MANDATORY
 *    L298N +12V  -> LiPo +   /  GND -> LiPo -
 *    Solenoid    -> OUT1 / OUT2
 *
 *  WHAT CHANGED FROM THE CRASHING VERSION
 *    - AP mode instead of joining a phone hotspot
 *    - JPEG output is copied into ONE pre-allocated PSRAM buffer and the
 *      fmt2jpg buffer is freed immediately. Previously the shared pointer
 *      was swapped and freed while the stream task could still be reading
 *      it, which corrupted the heap.
 *    - camera_config_t zero-initialised, fb_count = 2, GRAB_LATEST
 *    - Stream runs on its own server (port 81) so it never blocks page loads
 * ============================================================================
 */

#include "esp_camera.h"
#include <WiFi.h>
#include "esp_http_server.h"
#include <ekboond-weed-detector_inferencing.h>
#include "edge-impulse-sdk/dsp/image/image.hpp"

// ============================================================================
//  USER SETTINGS
// ============================================================================

static const char *AP_SSID = "EkBoond-Cam";
static const char *AP_PASS = "CHANGE_ME_PASSWORD";     // min 8 characters

#define ENABLE_STREAMING     true    // false = max detection speed, no video
#define JPEG_QUALITY         12      // 10 (best) .. 30 (fastest)

#define VALVE_IN1            D1      // GPIO2
#define VALVE_IN2            D2      // GPIO3

#define ROI_LEFT_FRACTION    (1.0f / 3.0f)
#define ROI_RIGHT_FRACTION   (2.0f / 3.0f)

#define CONFIDENCE_THRESHOLD 0.5f
#define MIN_VALVE_OPEN_MS    120     // anti-chatter; 0 to disable

#define FLIP_VERTICAL        1       // match your working capture sketch
#define FLIP_HORIZONTAL      0

// ============================================================================
//  FRAME GEOMETRY
// ============================================================================

#define FRAME_COLS        320
#define FRAME_ROWS        240
#define FRAME_BYTES       3

// crop_and_interpolate_rgb888() centre-crops to a square, then scales.
// 320x240 -> 240x240 square taken from x=40 -> scaled to 96x96.
#define CROP_SIZE         FRAME_ROWS                          // 240
#define CROP_OFFSET_X     ((FRAME_COLS - CROP_SIZE) / 2)      // 40
#define CROP_OFFSET_Y     0
#define MODEL_TO_DISPLAY  ((float)CROP_SIZE / (float)EI_CLASSIFIER_INPUT_WIDTH)

#define JPEG_STORE_SIZE   60000      // plenty for a 320x240 JPEG

// ============================================================================
//  CAMERA PINS — XIAO ESP32-S3 Sense
// ============================================================================

#define PWDN_GPIO_NUM   -1
#define RESET_GPIO_NUM  -1
#define XCLK_GPIO_NUM   10
#define SIOD_GPIO_NUM   40
#define SIOC_GPIO_NUM   39
#define Y9_GPIO_NUM     48
#define Y8_GPIO_NUM     11
#define Y7_GPIO_NUM     12
#define Y6_GPIO_NUM     14
#define Y5_GPIO_NUM     16
#define Y4_GPIO_NUM     18
#define Y3_GPIO_NUM     17
#define Y2_GPIO_NUM     15
#define VSYNC_GPIO_NUM  38
#define HREF_GPIO_NUM   47
#define PCLK_GPIO_NUM   13

// ============================================================================
//  GLOBALS
// ============================================================================

static bool debug_nn = false;

static uint8_t *display_buf   = nullptr;   // 320x240 RGB888, annotated
static uint8_t *inference_buf = nullptr;   // downscaled to 96x96 for the model
static uint8_t *jpeg_store    = nullptr;   // pre-allocated, NEVER freed

static size_t            shared_jpeg_len = 0;
static SemaphoreHandle_t jpeg_mutex      = nullptr;

static httpd_handle_t web_httpd    = NULL;   // port 80
static httpd_handle_t stream_httpd = NULL;   // port 81

static bool          valve_is_open   = false;
static unsigned long valve_opened_at = 0;
static unsigned long frame_count     = 0;
static unsigned long spray_count     = 0;
static float         current_fps     = 0.0f;

static int roi_left_model  = 0, roi_right_model = 0;
static int roi_left_disp   = 0, roi_right_disp  = 0;

// ============================================================================
//  VALVE
// ============================================================================

void valveOpen() {
  if (!valve_is_open) spray_count++;
  digitalWrite(VALVE_IN1, HIGH);
  digitalWrite(VALVE_IN2, LOW);
  valve_is_open   = true;
  valve_opened_at = millis();
}

void valveClose() {
  digitalWrite(VALVE_IN1, LOW);
  digitalWrite(VALVE_IN2, LOW);
  valve_is_open = false;
}

// ============================================================================
//  DRAWING  (display_buf is BGR byte order)
// ============================================================================

static inline void drawPixel(int x, int y, uint8_t r, uint8_t g, uint8_t b) {
  if (x < 0 || y < 0 || x >= FRAME_COLS || y >= FRAME_ROWS) return;
  size_t i = ((size_t)y * FRAME_COLS + x) * 3;
  display_buf[i + 0] = b;
  display_buf[i + 1] = g;
  display_buf[i + 2] = r;
}

static void drawVLine(int x, int y0, int y1, int t, uint8_t r, uint8_t g, uint8_t b) {
  for (int i = 0; i < t; i++)
    for (int y = y0; y <= y1; y++) drawPixel(x + i, y, r, g, b);
}

static void drawHLine(int x0, int x1, int y, int t, uint8_t r, uint8_t g, uint8_t b) {
  for (int i = 0; i < t; i++)
    for (int x = x0; x <= x1; x++) drawPixel(x, y + i, r, g, b);
}

static void drawRect(int x, int y, int w, int h, int t, uint8_t r, uint8_t g, uint8_t b) {
  drawHLine(x, x + w, y,     t, r, g, b);
  drawHLine(x, x + w, y + h, t, r, g, b);
  drawVLine(x,     y, y + h, t, r, g, b);
  drawVLine(x + w, y, y + h, t, r, g, b);
}

static void drawCross(int x, int y, int s, uint8_t r, uint8_t g, uint8_t b) {
  drawHLine(x - s, x + s, y, 2, r, g, b);
  drawVLine(x, y - s, y + s, 2, r, g, b);
}

// ============================================================================
//  WEB PAGE
// ============================================================================

static const char INDEX_HTML[] = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ek Boond - Weed Detector</title>
<style>
  body { font-family: system-ui, sans-serif; margin:0; padding:16px;
         background:#0d1117; color:#e6edf3; text-align:center; }
  h1 { font-size:20px; margin:4px 0 4px; }
  .sub { font-size:13px; color:#8b949e; margin-bottom:16px; }
  #stream { width:100%; max-width:640px; border-radius:8px;
            background:#000; border:1px solid #30363d; image-rendering:pixelated; }
  .legend { margin-top:16px; display:flex; gap:18px; flex-wrap:wrap;
            justify-content:center; font-size:13px; }
  .item { display:flex; align-items:center; gap:7px; }
  .sw { width:13px; height:13px; border-radius:3px; }
</style>
</head>
<body>
  <h1>Ek Boond &mdash; Weed Detector</h1>
  <div class="sub">Live feed with centre-third ROI</div>
  <img id="stream" alt="live feed">
  <div class="legend">
    <div class="item"><div class="sw" style="background:#ffd400"></div>ROI boundary</div>
    <div class="item"><div class="sw" style="background:#22c55e"></div>Weed outside</div>
    <div class="item"><div class="sw" style="background:#ef4444"></div>Spraying</div>
  </div>
<script>
  document.getElementById('stream').src =
    'http://' + location.hostname + ':81/stream';
</script>
</body>
</html>
)rawliteral";

// ============================================================================
//  HTTP HANDLERS
// ============================================================================

static esp_err_t index_handler(httpd_req_t *req) {
  httpd_resp_set_type(req, "text/html");
  return httpd_resp_send(req, INDEX_HTML, strlen(INDEX_HTML));
}

#define PART_BOUNDARY "ekboondframeboundary7391"
static const char *STREAM_CONTENT_TYPE =
    "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char *STREAM_BOUNDARY = "\r\n--" PART_BOUNDARY "\r\n";
static const char *STREAM_PART =
    "Content-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n";

static esp_err_t stream_handler(httpd_req_t *req) {
  char part_buf[64];
  esp_err_t res = httpd_resp_set_type(req, STREAM_CONTENT_TYPE);
  if (res != ESP_OK) return res;
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");

  while (true) {
    if (xSemaphoreTake(jpeg_mutex, portMAX_DELAY) == pdTRUE) {
      if (shared_jpeg_len > 0) {
        size_t hlen = snprintf(part_buf, sizeof(part_buf),
                               STREAM_PART, (unsigned)shared_jpeg_len);
        res = httpd_resp_send_chunk(req, STREAM_BOUNDARY, strlen(STREAM_BOUNDARY));
        if (res == ESP_OK) res = httpd_resp_send_chunk(req, part_buf, hlen);
        if (res == ESP_OK) res = httpd_resp_send_chunk(req,
                                    (const char *)jpeg_store, shared_jpeg_len);
      }
      xSemaphoreGive(jpeg_mutex);
    }
    if (res != ESP_OK) break;        // browser closed the stream
    vTaskDelay(40 / portTICK_PERIOD_MS);
  }
  return res;
}

// ============================================================================
//  CAMERA
// ============================================================================

bool initCamera() {
  camera_config_t config = {};          // zero-init, then assign — proven form
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer   = LEDC_TIMER_0;
  config.pin_d0       = Y2_GPIO_NUM;
  config.pin_d1       = Y3_GPIO_NUM;
  config.pin_d2       = Y4_GPIO_NUM;
  config.pin_d3       = Y5_GPIO_NUM;
  config.pin_d4       = Y6_GPIO_NUM;
  config.pin_d5       = Y7_GPIO_NUM;
  config.pin_d6       = Y8_GPIO_NUM;
  config.pin_d7       = Y9_GPIO_NUM;
  config.pin_xclk     = XCLK_GPIO_NUM;
  config.pin_pclk     = PCLK_GPIO_NUM;
  config.pin_vsync    = VSYNC_GPIO_NUM;
  config.pin_href     = HREF_GPIO_NUM;
  config.pin_sccb_sda = SIOD_GPIO_NUM;
  config.pin_sccb_scl = SIOC_GPIO_NUM;
  config.pin_pwdn     = PWDN_GPIO_NUM;
  config.pin_reset    = RESET_GPIO_NUM;
  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size   = FRAMESIZE_QVGA;      // 320x240
  config.jpeg_quality = 10;
  config.fb_count     = 2;
  config.fb_location  = CAMERA_FB_IN_PSRAM;
  config.grab_mode    = CAMERA_GRAB_LATEST;

  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    Serial.printf("[error] camera init failed: 0x%x\n", err);
    return false;
  }

  sensor_t *s = esp_camera_sensor_get();
  if (s) {
    s->set_vflip(s, FLIP_VERTICAL);
  }
  return true;
}

/**
 * Capture -> RGB888 into display_buf (kept full-res for annotation),
 * then a downscaled copy into inference_buf for the model.
 */
bool captureFrame() {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    Serial.println("[error] capture failed");
    return false;
  }

  bool ok = fmt2rgb888(fb->buf, fb->len, PIXFORMAT_JPEG, display_buf);
  esp_camera_fb_return(fb);

  if (!ok) {
    Serial.println("[error] JPEG -> RGB888 failed");
    return false;
  }

  memcpy(inference_buf, display_buf, (size_t)FRAME_COLS * FRAME_ROWS * 3);

  ei::image::processing::crop_and_interpolate_rgb888(
      inference_buf, FRAME_COLS, FRAME_ROWS,
      inference_buf, EI_CLASSIFIER_INPUT_WIDTH, EI_CLASSIFIER_INPUT_HEIGHT);

  return true;
}

static int ei_camera_get_data(size_t offset, size_t length, float *out_ptr) {
  size_t pixel_ix = offset * 3;
  size_t left     = length;
  size_t out_ix   = 0;
  while (left != 0) {
    out_ptr[out_ix] = (inference_buf[pixel_ix + 2] << 16) +
                      (inference_buf[pixel_ix + 1] << 8)  +
                       inference_buf[pixel_ix];
    out_ix++;
    pixel_ix += 3;
    left--;
  }
  return 0;
}

// ============================================================================
//  WIFI + SERVERS
// ============================================================================

bool startWiFi() {
  WiFi.mode(WIFI_AP);
  if (!WiFi.softAP(AP_SSID, AP_PASS)) {
    Serial.println("[error] could not start hotspot");
    return false;
  }
  WiFi.setSleep(false);
  Serial.println();
  Serial.println("------------------------------------------------");
  Serial.printf("  JOIN WIFI : %s   (password: %s)\n", AP_SSID, AP_PASS);
  Serial.printf("  THEN OPEN : http://%s\n", WiFi.softAPIP().toString().c_str());
  Serial.println("------------------------------------------------");
  Serial.println();
  return true;
}

void startServers() {
  httpd_config_t config = HTTPD_DEFAULT_CONFIG();
  config.server_port = 80;

  httpd_uri_t index_uri = {};
  index_uri.uri     = "/";
  index_uri.method  = HTTP_GET;
  index_uri.handler = index_handler;

  if (httpd_start(&web_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(web_httpd, &index_uri);
  } else {
    Serial.println("[error] web server failed to start");
  }

  // Stream on its own server so it never blocks the page
  config.server_port += 1;   // 81
  config.ctrl_port   += 1;

  httpd_uri_t stream_uri = {};
  stream_uri.uri     = "/stream";
  stream_uri.method  = HTTP_GET;
  stream_uri.handler = stream_handler;

  if (httpd_start(&stream_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(stream_httpd, &stream_uri);
  } else {
    Serial.println("[error] stream server failed to start");
  }
}

// ============================================================================
//  SETUP
// ============================================================================

void setup() {
  Serial.begin(115200);

  // Valve pins first, closed, before anything can go wrong
  pinMode(VALVE_IN1, OUTPUT);
  pinMode(VALVE_IN2, OUTPUT);
  valveClose();

  delay(1500);
  Serial.println("\n=== Ek Boond - Weed-Sensing Sprayer ===");

  if (!psramFound()) {
    Serial.println("[error] PSRAM not found. Tools > PSRAM > OPI PSRAM, then re-upload.");
    while (true) delay(1000);
  }

  // --- ROI boundaries -------------------------------------------------------
  roi_left_model  = (int)(EI_CLASSIFIER_INPUT_WIDTH * ROI_LEFT_FRACTION);
  roi_right_model = (int)(EI_CLASSIFIER_INPUT_WIDTH * ROI_RIGHT_FRACTION);
  roi_left_disp   = CROP_OFFSET_X + (int)(roi_left_model  * MODEL_TO_DISPLAY);
  roi_right_disp  = CROP_OFFSET_X + (int)(roi_right_model * MODEL_TO_DISPLAY);

  Serial.printf("model input : %d x %d\n",
                EI_CLASSIFIER_INPUT_WIDTH, EI_CLASSIFIER_INPUT_HEIGHT);
  Serial.printf("ROI (model) : x = %d to %d\n", roi_left_model, roi_right_model);
  Serial.printf("ROI (frame) : x = %d to %d\n", roi_left_disp,  roi_right_disp);
  Serial.printf("streaming   : %s\n", ENABLE_STREAMING ? "ON" : "OFF");

  // --- Buffers --------------------------------------------------------------
  size_t full = (size_t)FRAME_COLS * FRAME_ROWS * FRAME_BYTES;
  display_buf   = (uint8_t *)ps_malloc(full);
  inference_buf = (uint8_t *)ps_malloc(full);
  jpeg_store    = (uint8_t *)ps_malloc(JPEG_STORE_SIZE);

  if (!display_buf || !inference_buf || !jpeg_store) {
    Serial.println("[error] PSRAM allocation failed");
    while (true) delay(1000);
  }

  jpeg_mutex = xSemaphoreCreateMutex();

  if (!initCamera())  { while (true) delay(1000); }

#if ENABLE_STREAMING
  if (!startWiFi())   { while (true) delay(1000); }
  startServers();
#endif

  Serial.println("ready\n");
}

// ============================================================================
//  MAIN LOOP  — detection and valve run here, independent of any browser
// ============================================================================

void loop() {
  unsigned long t0 = millis();
  frame_count++;

  if (!captureFrame()) {
    valveClose();
    delay(100);
    return;
  }

  // --- Inference ------------------------------------------------------------
  ei::signal_t signal;
  signal.total_length = EI_CLASSIFIER_INPUT_WIDTH * EI_CLASSIFIER_INPUT_HEIGHT;
  signal.get_data     = &ei_camera_get_data;

  ei_impulse_result_t result = { 0 };
  EI_IMPULSE_ERROR err = run_classifier(&signal, &result, debug_nn);
  if (err != EI_IMPULSE_OK) {
    Serial.printf("[error] run_classifier: %d\n", err);
    valveClose();
    return;
  }

  // --- ROI bands ------------------------------------------------------------
#if ENABLE_STREAMING
  drawVLine(roi_left_disp,  0, FRAME_ROWS - 1, 2, 255, 212, 0);
  drawVLine(roi_right_disp, 0, FRAME_ROWS - 1, 2, 255, 212, 0);
#endif

  // --- Detections -----------------------------------------------------------
  bool weed_in_centre = false;
  int  detections = 0, centre_hits = 0;

#if EI_CLASSIFIER_OBJECT_DETECTION == 1
  for (uint32_t i = 0; i < result.bounding_boxes_count; i++) {
    ei_impulse_result_bounding_box_t bb = result.bounding_boxes[i];
    if (bb.value < CONFIDENCE_THRESHOLD) continue;

    detections++;

    // FOMO returns a centroid cell — true centre is x + width/2
    int cx = bb.x + (bb.width  / 2);
    int cy = bb.y + (bb.height / 2);
    bool in_roi = (cx >= roi_left_model && cx <= roi_right_model);
    if (in_roi) { weed_in_centre = true; centre_hits++; }

#if ENABLE_STREAMING
    int dx  = CROP_OFFSET_X + (int)(cx * MODEL_TO_DISPLAY);
    int dy  = CROP_OFFSET_Y + (int)(cy * MODEL_TO_DISPLAY);
    int box = (int)(bb.width * MODEL_TO_DISPLAY);
    if (box < 20) box = 20;

    if (in_roi) {
      drawRect(dx - box/2, dy - box/2, box, box, 3, 239, 68, 68);
      drawCross(dx, dy, 9, 239, 68, 68);
    } else {
      drawRect(dx - box/2, dy - box/2, box, box, 2, 34, 197, 94);
      drawCross(dx, dy, 6, 34, 197, 94);
    }
#endif

    Serial.printf("  [%s] %.2f  centroid (%d,%d)  %s\n",
                  bb.label, bb.value, cx, cy,
                  in_roi ? "<<< CENTRE" : "outside");
  }
#endif

  // --- Valve ----------------------------------------------------------------
  if (weed_in_centre) {
    valveOpen();
  } else if (valve_is_open && (millis() - valve_opened_at >= MIN_VALVE_OPEN_MS)) {
    valveClose();
  }

  // --- Encode and publish ---------------------------------------------------
#if ENABLE_STREAMING
  if (valve_is_open) {
    drawRect(0, 0, FRAME_COLS - 5, FRAME_ROWS - 5, 4, 239, 68, 68);
  }

  uint8_t *jpg_buf = NULL;
  size_t   jpg_len = 0;

  if (fmt2jpg(display_buf, (size_t)FRAME_COLS * FRAME_ROWS * 3,
              FRAME_COLS, FRAME_ROWS, PIXFORMAT_RGB888,
              JPEG_QUALITY, &jpg_buf, &jpg_len)) {

    if (jpg_len <= JPEG_STORE_SIZE) {
      if (xSemaphoreTake(jpeg_mutex, portMAX_DELAY) == pdTRUE) {
        memcpy(jpeg_store, jpg_buf, jpg_len);   // copy into the fixed buffer
        shared_jpeg_len = jpg_len;
        xSemaphoreGive(jpeg_mutex);
      }
    } else {
      Serial.printf("[warn] JPEG too big (%u bytes) - raise JPEG_QUALITY\n",
                    (unsigned)jpg_len);
    }
    free(jpg_buf);      // freed every time, immediately — no dangling pointer
  }
#endif

  // --- Report ---------------------------------------------------------------
  unsigned long dt = millis() - t0;
  if (dt > 0) current_fps = 1000.0f / (float)dt;

  if (detections > 0) {
    Serial.printf("Frame %lu | %d weed(s), %d centre | VALVE %s | %.1f fps | sprays %lu\n",
                  frame_count, detections, centre_hits,
                  valve_is_open ? "OPEN ***SPRAYING***" : "closed",
                  current_fps, spray_count);
    Serial.printf("          DSP %d ms | Inference %d ms | Loop %lu ms\n\n",
                  result.timing.dsp, result.timing.classification, dt);
  }
}
