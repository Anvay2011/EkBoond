/*
 * ============================================================================
 *  Ek Boond — Weed-Sensing Sprayer Module   [v5 — the actual fix]
 *  XIAO ESP32-S3 Sense + Edge Impulse FOMO + L298N + 12V solenoid
 * ============================================================================
 *
 *  WHAT WAS ACTUALLY WRONG
 *    v2, v3 and v4 all crashed with the SAME backtrace despite using three
 *    completely different buffer strategies. That ruled out buffer handling.
 *
 *    The cause is a STACK OVERFLOW. Arduino's loop() runs in a FreeRTOS task
 *    with only 8 KB of stack. Edge Impulse FOMO inference (run_classifier)
 *    with the ESP-NN kernels needs far more than that. It was writing past
 *    the end of the task stack and into the heap, which is why the corruption
 *    showed up as "CORRUPT HEAP: Bad head" with canary values that looked
 *    like image coordinates (0x00270027 = two 16-bit 39s) rather than random
 *    memory.
 *
 *    v5 runs detection in its OWN task with a 48 KB stack. loop() does
 *    nothing. This is the standard pattern for running TFLite on ESP32.
 *
 *    Buffer handling stays as in v4 (RGB565 + hand-written downscale, one
 *    allocation in setup) because that is genuinely the cleanest approach
 *    even though it was not the bug.
 *
 *  HOW TO USE
 *    1. Upload (Board: XIAO_ESP32S3, PSRAM: OPI PSRAM, Partition: Huge APP)
 *    2. Laptop joins WiFi  "EkBoond-Cam"  password  "CHANGE_ME_PASSWORD"
 *    3. Open  http://192.168.4.1
 *
 *  IF IT STILL CRASHES
 *    Raise DETECT_TASK_STACK to 65536. The serial monitor prints the task's
 *    remaining stack headroom every 50 frames — if that number approaches
 *    zero, the stack is still too small.
 *
 *  WIRING
 *    L298N IN1 -> D1 (GPIO2)   |  L298N IN2 -> D2 (GPIO3)
 *    L298N ENA -> jumper ON    |  L298N 5V  -> XIAO 5V pin (NOT 3V3)
 *    L298N GND -> XIAO GND     <-- COMMON GROUND MANDATORY
 *    L298N +12V -> LiPo +      |  L298N GND -> LiPo -
 *    Solenoid  -> OUT1 / OUT2
 * ============================================================================
 */

#include "esp_camera.h"
#include <WiFi.h>
#include "esp_http_server.h"
#include <ekboond-weed-detector_inferencing.h>

// ============================================================================
//  SETTINGS
// ============================================================================

static const char *AP_SSID = "EkBoond-Cam";
static const char *AP_PASS = "CHANGE_ME_PASSWORD";

#define ENABLE_STREAMING     true
#define STREAM_JPEG_QUALITY  80

#define DETECT_TASK_STACK    49152   // 48 KB — raise to 65536 if still unstable
#define DETECT_TASK_CORE     1       // core 0 runs WiFi; keep inference off it

#define VALVE_IN1            D1      // GPIO2
#define VALVE_IN2            D2      // GPIO3

#define ROI_LEFT_FRACTION    (1.0f / 3.0f)
#define ROI_RIGHT_FRACTION   (2.0f / 3.0f)

#define CONFIDENCE_THRESHOLD 0.5f
#define MIN_VALVE_OPEN_MS    120
#define MAX_REPORTED_DETS    10

#define FLIP_VERTICAL        1

// ============================================================================
//  GEOMETRY
// ============================================================================

#define FRAME_COLS     320
#define FRAME_ROWS     240

#define CROP_SIZE      FRAME_ROWS                      // 240
#define CROP_OFF_X     ((FRAME_COLS - CROP_SIZE) / 2)  // 40
#define CROP_OFF_Y     0

#define MODEL_W        EI_CLASSIFIER_INPUT_WIDTH       // 96
#define MODEL_H        EI_CLASSIFIER_INPUT_HEIGHT      // 96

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

static bool      debug_nn  = false;
static uint8_t  *model_buf = nullptr;     // 96*96*3, allocated once

static httpd_handle_t web_httpd    = NULL;
static httpd_handle_t stream_httpd = NULL;

static TaskHandle_t detect_task_handle = NULL;

static volatile bool          valve_is_open   = false;
static unsigned long valve_opened_at = 0;
static unsigned long frame_count     = 0;
static volatile unsigned long spray_count = 0;
static volatile float current_fps    = 0.0f;
static volatile int   last_inf_ms    = 0;

static int   roi_left_model = 0, roi_right_model = 0;
static float roi_left_frac  = 0.0f, roi_right_frac = 0.0f;

typedef struct { float x, y, conf; bool in_roi; } det_t;
static det_t             dets[MAX_REPORTED_DETS];
static int               det_count = 0;
static SemaphoreHandle_t det_mutex = nullptr;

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
//  RGB565 -> RGB888 DOWNSCALE   (no allocation)
// ============================================================================

static void rgb565_to_model(const uint8_t *src) {
  const float step = (float)CROP_SIZE / (float)MODEL_W;   // 2.5

  for (int my = 0; my < MODEL_H; my++) {
    int sy = CROP_OFF_Y + (int)(my * step);
    if (sy >= FRAME_ROWS) sy = FRAME_ROWS - 1;

    const uint8_t *row = src + (size_t)sy * FRAME_COLS * 2;
    uint8_t *out = model_buf + (size_t)my * MODEL_W * 3;

    for (int mx = 0; mx < MODEL_W; mx++) {
      int sx = CROP_OFF_X + (int)(mx * step);
      if (sx >= FRAME_COLS) sx = FRAME_COLS - 1;

      uint16_t p = ((uint16_t)row[sx * 2] << 8) | row[sx * 2 + 1];

      out[mx * 3 + 0] = (uint8_t)(( p        & 0x1F) << 3);   // B
      out[mx * 3 + 1] = (uint8_t)(((p >>  5) & 0x3F) << 2);   // G
      out[mx * 3 + 2] = (uint8_t)(((p >> 11) & 0x1F) << 3);   // R
    }
  }
}

static int ei_camera_get_data(size_t offset, size_t length, float *out_ptr) {
  size_t px = offset * 3, left = length, o = 0;
  while (left--) {
    out_ptr[o++] = (model_buf[px + 2] << 16) +
                   (model_buf[px + 1] << 8)  +
                    model_buf[px];
    px += 3;
  }
  return 0;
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
  h1 { font-size:20px; margin:4px 0 2px; }
  .sub { font-size:13px; color:#8b949e; margin-bottom:14px; }
  #wrap { position:relative; display:inline-block; max-width:640px; width:100%; }
  #stream { width:100%; display:block; border-radius:8px;
            background:#000; border:1px solid #30363d; }
  #ovl { position:absolute; inset:0; width:100%; height:100%; pointer-events:none; }
  #spray { position:absolute; inset:0; border:5px solid #ef4444;
           border-radius:8px; opacity:0; transition:opacity .08s; }
  #spray.on { opacity:1; }
  .bar { margin-top:12px; display:flex; gap:18px; flex-wrap:wrap;
         justify-content:center; font-size:13px; color:#8b949e; }
  .stat b { color:#e6edf3; }
  .legend { margin-top:10px; display:flex; gap:18px; flex-wrap:wrap;
            justify-content:center; font-size:13px; }
  .item { display:flex; align-items:center; gap:7px; }
  .sw { width:13px; height:13px; border-radius:3px; }
</style>
</head>
<body>
  <h1>Ek Boond &mdash; Weed Detector</h1>
  <div class="sub">Live feed &middot; centre-third region of interest</div>

  <div id="wrap">
    <img id="stream" alt="live feed">
    <svg id="ovl" viewBox="0 0 1000 750" preserveAspectRatio="none"></svg>
    <div id="spray"></div>
  </div>

  <div class="bar">
    <div class="stat">FPS <b id="fps">-</b></div>
    <div class="stat">Inference <b id="inf">-</b> ms</div>
    <div class="stat">Weeds <b id="n">0</b></div>
    <div class="stat">Sprays <b id="sp">0</b></div>
  </div>

  <div class="legend">
    <div class="item"><div class="sw" style="background:#ffd400"></div>ROI boundary</div>
    <div class="item"><div class="sw" style="background:#22c55e"></div>Outside</div>
    <div class="item"><div class="sw" style="background:#ef4444"></div>Spraying</div>
  </div>

<script>
  const W = 1000, H = 750;
  const ovl   = document.getElementById('ovl');
  const spray = document.getElementById('spray');

  document.getElementById('stream').src =
    'http://' + location.hostname + ':81/stream';

  function draw(d) {
    let s = '';
    const lx = d.roiL * W, rx = d.roiR * W;
    s += '<rect x="'+lx+'" y="0" width="'+(rx-lx)+'" height="'+H+'" fill="#ffd400" opacity="0.07"/>';
    s += '<line x1="'+lx+'" y1="0" x2="'+lx+'" y2="'+H+'" stroke="#ffd400" stroke-width="3"/>';
    s += '<line x1="'+rx+'" y1="0" x2="'+rx+'" y2="'+H+'" stroke="#ffd400" stroke-width="3"/>';

    for (const p of d.dets) {
      const cx = p.x * W, cy = p.y * H;
      const col = p.roi ? '#ef4444' : '#22c55e';
      const r   = p.roi ? 34 : 26;
      s += '<circle cx="'+cx+'" cy="'+cy+'" r="'+r+'" fill="none" stroke="'+col+'" stroke-width="4"/>';
      s += '<line x1="'+(cx-14)+'" y1="'+cy+'" x2="'+(cx+14)+'" y2="'+cy+'" stroke="'+col+'" stroke-width="3"/>';
      s += '<line x1="'+cx+'" y1="'+(cy-14)+'" x2="'+cx+'" y2="'+(cy+14)+'" stroke="'+col+'" stroke-width="3"/>';
      s += '<text x="'+(cx+r+6)+'" y="'+(cy+5)+'" fill="'+col+'" font-size="22">'+p.conf.toFixed(2)+'</text>';
    }

    ovl.innerHTML = s;
    spray.classList.toggle('on', d.valve);
    document.getElementById('fps').textContent = d.fps.toFixed(1);
    document.getElementById('inf').textContent = d.inf;
    document.getElementById('n').textContent   = d.dets.length;
    document.getElementById('sp').textContent  = d.sprays;
  }

  async function poll() {
    try {
      const r = await fetch('/det?t=' + Date.now(), { cache: 'no-store' });
      if (r.ok) draw(await r.json());
    } catch (e) {}
    setTimeout(poll, 120);
  }
  poll();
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

static esp_err_t det_handler(httpd_req_t *req) {
  char json[768];
  int  n = 0;

  n += snprintf(json + n, sizeof(json) - n,
                "{\"roiL\":%.4f,\"roiR\":%.4f,\"valve\":%s,"
                "\"fps\":%.1f,\"inf\":%d,\"sprays\":%lu,\"dets\":[",
                roi_left_frac, roi_right_frac,
                valve_is_open ? "true" : "false",
                current_fps, last_inf_ms, spray_count);

  if (xSemaphoreTake(det_mutex, pdMS_TO_TICKS(50)) == pdTRUE) {
    for (int i = 0; i < det_count && n < (int)sizeof(json) - 80; i++) {
      n += snprintf(json + n, sizeof(json) - n,
                    "%s{\"x\":%.4f,\"y\":%.4f,\"conf\":%.2f,\"roi\":%s}",
                    i ? "," : "",
                    dets[i].x, dets[i].y, dets[i].conf,
                    dets[i].in_roi ? "true" : "false");
    }
    xSemaphoreGive(det_mutex);
  }

  n += snprintf(json + n, sizeof(json) - n, "]}");

  httpd_resp_set_type(req, "application/json");
  httpd_resp_set_hdr(req, "Cache-Control", "no-store");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  return httpd_resp_send(req, json, n);
}

#define PART_BOUNDARY "ekboondframeboundary7391"
static const char *STREAM_CONTENT_TYPE =
    "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char *STREAM_BOUNDARY = "\r\n--" PART_BOUNDARY "\r\n";
static const char *STREAM_PART_HDR = "Content-Type: image/jpeg\r\n\r\n";

static size_t jpg_chunk_cb(void *arg, size_t index, const void *data, size_t len) {
  httpd_req_t *req = (httpd_req_t *)arg;
  if (len == 0) return 0;
  if (httpd_resp_send_chunk(req, (const char *)data, len) != ESP_OK) return 0;
  return len;
}

static esp_err_t stream_handler(httpd_req_t *req) {
  esp_err_t res = httpd_resp_set_type(req, STREAM_CONTENT_TYPE);
  if (res != ESP_OK) return res;
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");

  while (true) {
    camera_fb_t *fb = esp_camera_fb_get();
    if (!fb) { res = ESP_FAIL; break; }

    res = httpd_resp_send_chunk(req, STREAM_BOUNDARY, strlen(STREAM_BOUNDARY));
    if (res == ESP_OK)
      res = httpd_resp_send_chunk(req, STREAM_PART_HDR, strlen(STREAM_PART_HDR));
    if (res == ESP_OK) {
      if (!frame2jpg_cb(fb, STREAM_JPEG_QUALITY, jpg_chunk_cb, (void *)req))
        res = ESP_FAIL;
    }

    esp_camera_fb_return(fb);
    if (res != ESP_OK) break;
    vTaskDelay(40 / portTICK_PERIOD_MS);
  }
  return res;
}

// ============================================================================
//  CAMERA
// ============================================================================

bool initCamera() {
  camera_config_t config = {};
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
  config.pixel_format = PIXFORMAT_RGB565;
  config.frame_size   = FRAMESIZE_QVGA;
  config.fb_count     = 2;
  config.fb_location  = CAMERA_FB_IN_PSRAM;
  config.grab_mode    = CAMERA_GRAB_LATEST;

  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    Serial.printf("[error] camera init failed: 0x%x\n", err);
    return false;
  }

  sensor_t *s = esp_camera_sensor_get();
  if (s) s->set_vflip(s, FLIP_VERTICAL);
  return true;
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
  Serial.println("\n------------------------------------------------");
  Serial.printf("  JOIN WIFI : %s   (password: %s)\n", AP_SSID, AP_PASS);
  Serial.printf("  THEN OPEN : http://%s\n", WiFi.softAPIP().toString().c_str());
  Serial.println("------------------------------------------------\n");
  return true;
}

void startServers() {
  httpd_config_t config = HTTPD_DEFAULT_CONFIG();
  config.server_port      = 80;
  config.max_uri_handlers = 4;

  httpd_uri_t index_uri = {};
  index_uri.uri = "/";    index_uri.method = HTTP_GET; index_uri.handler = index_handler;
  httpd_uri_t det_uri = {};
  det_uri.uri = "/det";   det_uri.method   = HTTP_GET; det_uri.handler   = det_handler;

  if (httpd_start(&web_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(web_httpd, &index_uri);
    httpd_register_uri_handler(web_httpd, &det_uri);
  } else {
    Serial.println("[error] web server failed to start");
  }

  config.server_port += 1;
  config.ctrl_port   += 1;

  httpd_uri_t stream_uri = {};
  stream_uri.uri = "/stream"; stream_uri.method = HTTP_GET; stream_uri.handler = stream_handler;

  if (httpd_start(&stream_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(stream_httpd, &stream_uri);
  } else {
    Serial.println("[error] stream server failed to start");
  }
}

// ============================================================================
//  DETECTION TASK  — runs with its own large stack
// ============================================================================

void detectionTask(void *param) {
  Serial.printf("detection task started on core %d, stack %d bytes\n",
                xPortGetCoreID(), DETECT_TASK_STACK);

  const float m2d = (float)CROP_SIZE / (float)MODEL_W;

  while (true) {
    unsigned long t0 = millis();
    frame_count++;

    camera_fb_t *fb = esp_camera_fb_get();
    if (!fb) {
      valveClose();
      vTaskDelay(50 / portTICK_PERIOD_MS);
      continue;
    }

    rgb565_to_model(fb->buf);
    esp_camera_fb_return(fb);

    ei::signal_t signal;
    signal.total_length = MODEL_W * MODEL_H;
    signal.get_data     = &ei_camera_get_data;

    ei_impulse_result_t result = { 0 };
    EI_IMPULSE_ERROR err = run_classifier(&signal, &result, debug_nn);
    if (err != EI_IMPULSE_OK) {
      Serial.printf("[error] run_classifier: %d\n", err);
      valveClose();
      vTaskDelay(50 / portTICK_PERIOD_MS);
      continue;
    }
    last_inf_ms = result.timing.classification;

    bool weed_in_centre = false;
    int  n = 0, centre_hits = 0;
    det_t local[MAX_REPORTED_DETS];

#if EI_CLASSIFIER_OBJECT_DETECTION == 1
    for (uint32_t i = 0; i < result.bounding_boxes_count && n < MAX_REPORTED_DETS; i++) {
      ei_impulse_result_bounding_box_t bb = result.bounding_boxes[i];
      if (bb.value < CONFIDENCE_THRESHOLD) continue;

      // FOMO returns a centroid cell — true centre is x + width/2
      int cx = bb.x + (bb.width  / 2);
      int cy = bb.y + (bb.height / 2);

      bool in_roi = (cx >= roi_left_model && cx <= roi_right_model);
      if (in_roi) { weed_in_centre = true; centre_hits++; }

      local[n].x      = (CROP_OFF_X + cx * m2d) / (float)FRAME_COLS;
      local[n].y      = (CROP_OFF_Y + cy * m2d) / (float)FRAME_ROWS;
      local[n].conf   = bb.value;
      local[n].in_roi = in_roi;
      n++;

      Serial.printf("  [%s] %.2f  centroid (%d,%d)  %s\n",
                    bb.label, bb.value, cx, cy, in_roi ? "<<< CENTRE" : "outside");
    }
#endif

    if (xSemaphoreTake(det_mutex, pdMS_TO_TICKS(20)) == pdTRUE) {
      for (int i = 0; i < n; i++) dets[i] = local[i];
      det_count = n;
      xSemaphoreGive(det_mutex);
    }

    if (weed_in_centre) {
      valveOpen();
    } else if (valve_is_open && (millis() - valve_opened_at >= MIN_VALVE_OPEN_MS)) {
      valveClose();
    }

    unsigned long dt = millis() - t0;
    if (dt > 0) current_fps = 1000.0f / (float)dt;

    if (n > 0) {
      Serial.printf("Frame %lu | %d weed(s), %d centre | VALVE %s | %.1f fps | sprays %lu | inf %d ms\n\n",
                    frame_count, n, centre_hits,
                    valve_is_open ? "OPEN ***SPRAYING***" : "closed",
                    current_fps, spray_count, last_inf_ms);
    }

    // Stack headroom check — if this approaches 0, raise DETECT_TASK_STACK
    if (frame_count % 50 == 0) {
      Serial.printf("[stack] detection task headroom: %u bytes | heap free: %u\n",
                    (unsigned)uxTaskGetStackHighWaterMark(NULL),
                    (unsigned)ESP.getFreeHeap());
    }

    vTaskDelay(1);   // yield so the web server tasks can run
  }
}

// ============================================================================
//  SETUP
// ============================================================================

void setup() {
  Serial.begin(115200);

  pinMode(VALVE_IN1, OUTPUT);
  pinMode(VALVE_IN2, OUTPUT);
  valveClose();

  delay(1500);
  Serial.println("\n=== Ek Boond - Weed-Sensing Sprayer (v5) ===");

  if (!psramFound()) {
    Serial.println("[error] PSRAM not found. Tools > PSRAM > OPI PSRAM.");
    while (true) delay(1000);
  }

  roi_left_model  = (int)(MODEL_W * ROI_LEFT_FRACTION);
  roi_right_model = (int)(MODEL_W * ROI_RIGHT_FRACTION);

  const float m2d = (float)CROP_SIZE / (float)MODEL_W;
  roi_left_frac  = (CROP_OFF_X + roi_left_model  * m2d) / (float)FRAME_COLS;
  roi_right_frac = (CROP_OFF_X + roi_right_model * m2d) / (float)FRAME_COLS;

  Serial.printf("model input : %d x %d\n", MODEL_W, MODEL_H);
  Serial.printf("ROI (model) : x = %d to %d\n", roi_left_model, roi_right_model);
  Serial.printf("ROI (frac)  : %.3f to %.3f\n", roi_left_frac, roi_right_frac);

  model_buf = (uint8_t *)ps_malloc((size_t)MODEL_W * MODEL_H * 3);
  if (!model_buf) {
    Serial.println("[error] model buffer allocation failed");
    while (true) delay(1000);
  }

  det_mutex = xSemaphoreCreateMutex();

  if (!initCamera()) { while (true) delay(1000); }

#if ENABLE_STREAMING
  if (!startWiFi())  { while (true) delay(1000); }
  startServers();
#endif

  // ---- THE FIX: inference gets its own task with a proper stack ------------
  BaseType_t ok = xTaskCreatePinnedToCore(
      detectionTask,
      "detect",
      DETECT_TASK_STACK,
      NULL,
      1,                      // priority
      &detect_task_handle,
      DETECT_TASK_CORE);

  if (ok != pdPASS) {
    Serial.println("[error] could not create detection task - lower DETECT_TASK_STACK");
    while (true) delay(1000);
  }

  Serial.println("ready\n");
}

// ============================================================================
//  LOOP — deliberately empty. All work happens in detectionTask.
// ============================================================================

void loop() {
  vTaskDelay(1000 / portTICK_PERIOD_MS);
}
