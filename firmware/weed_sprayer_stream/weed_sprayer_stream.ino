/*
 * ============================================================================
 *  Ek Boond — Weed-Sensing Sprayer Module  [WITH LIVE VIDEO STREAM]
 *  XIAO ESP32-S3 Sense + Edge Impulse FOMO + L298N + 12V solenoid
 * ============================================================================
 *
 *  WHAT IT DOES
 *    1. Captures a frame, runs the FOMO weed detector
 *    2. Opens the valve if a weed centroid is in the CENTRE THIRD of frame
 *    3. Draws the ROI bands + detections onto the frame
 *    4. Serves it as an MJPEG stream over WiFi
 *
 *    Detection and valve control run in loop() and DO NOT depend on a browser
 *    being connected. The web server just serves the most recent frame.
 *
 *  HOW TO VIEW
 *    1. Turn on your phone's hotspot, set WIFI_SSID / WIFI_PASSWORD below
 *    2. Flash, open Serial Monitor at 115200
 *    3. It prints an IP address, e.g.  http://192.168.43.101
 *    4. Connect your LAPTOP to the same hotspot, open that URL in a browser
 *
 *  OVERLAY KEY
 *    Yellow vertical lines  = ROI boundaries (centre third)
 *    Green box              = weed detected OUTSIDE the ROI (no spray)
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
 *  BOARD SETTINGS (Arduino IDE)
 *    Board:      XIAO_ESP32S3
 *    PSRAM:      OPI PSRAM          <-- REQUIRED
 *    Partition:  Huge APP (3MB No OTA/1MB SPIFFS)
 *
 *  PERFORMANCE NOTE
 *    Streaming costs frame rate. Encoding a 320x240 JPEG every frame drops
 *    you to roughly 3-6 fps. That is fine for testing and filming, but for
 *    an actual field run set ENABLE_STREAMING to false — the detection loop
 *    then runs several times faster, which matters for spray timing.
 * ============================================================================
 */

#include <WiFi.h>
#include "esp_http_server.h"
#include "esp_camera.h"
#include <ekboond-weed-detector_inferencing.h>
#include "edge-impulse-sdk/dsp/image/image.hpp"

// ============================================================================
//  USER SETTINGS
// ============================================================================

// --- WiFi (your phone's hotspot) -------------------------------------------
const char *WIFI_SSID     = "YOUR_WIFI_NAME";
const char *WIFI_PASSWORD = "YOUR_WIFI_PASSWORD";

// --- Streaming --------------------------------------------------------------
#define ENABLE_STREAMING     true    // false = max detection speed, no video
#define JPEG_QUALITY         12      // 10 (best) .. 30 (worst/fastest)

// --- Valve control pins -----------------------------------------------------
#define VALVE_IN1            D1      // GPIO2
#define VALVE_IN2            D2      // GPIO3

// --- Region of interest (fractions of frame width) --------------------------
#define ROI_LEFT_FRACTION    (1.0f / 3.0f)
#define ROI_RIGHT_FRACTION   (2.0f / 3.0f)

// --- Detection --------------------------------------------------------------
#define CONFIDENCE_THRESHOLD 0.5f

// --- Anti-chatter -----------------------------------------------------------
#define MIN_VALVE_OPEN_MS    120     // 0 to disable

// ============================================================================
//  FRAME BUFFER GEOMETRY
// ============================================================================

#define EI_CAMERA_RAW_FRAME_BUFFER_COLS   320
#define EI_CAMERA_RAW_FRAME_BUFFER_ROWS   240
#define EI_CAMERA_FRAME_BYTE_SIZE         3

// crop_and_interpolate_rgb888() centre-crops to a square, then scales.
// 320x240 -> square 240x240 taken from x=40, then scaled down to 96x96.
// These constants map model coordinates back onto the display frame.
#define CROP_SIZE        EI_CAMERA_RAW_FRAME_BUFFER_ROWS            // 240
#define CROP_OFFSET_X    ((EI_CAMERA_RAW_FRAME_BUFFER_COLS - CROP_SIZE) / 2)  // 40
#define CROP_OFFSET_Y    0
#define MODEL_TO_DISPLAY ((float)CROP_SIZE / (float)EI_CLASSIFIER_INPUT_WIDTH) // 2.5

// ============================================================================
//  CAMERA PIN MAP — XIAO ESP32-S3 Sense (OV2640)
// ============================================================================

#define PWDN_GPIO_NUM     -1
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM     10
#define SIOD_GPIO_NUM     40
#define SIOC_GPIO_NUM     39
#define Y9_GPIO_NUM       48
#define Y8_GPIO_NUM       11
#define Y7_GPIO_NUM       12
#define Y6_GPIO_NUM       14
#define Y5_GPIO_NUM       16
#define Y4_GPIO_NUM       18
#define Y3_GPIO_NUM       17
#define Y2_GPIO_NUM       15
#define VSYNC_GPIO_NUM    38
#define HREF_GPIO_NUM     47
#define PCLK_GPIO_NUM     13

static camera_config_t camera_config = {
    .pin_pwdn     = PWDN_GPIO_NUM,
    .pin_reset    = RESET_GPIO_NUM,
    .pin_xclk     = XCLK_GPIO_NUM,
    .pin_sscb_sda = SIOD_GPIO_NUM,
    .pin_sscb_scl = SIOC_GPIO_NUM,

    .pin_d7 = Y9_GPIO_NUM,
    .pin_d6 = Y8_GPIO_NUM,
    .pin_d5 = Y7_GPIO_NUM,
    .pin_d4 = Y6_GPIO_NUM,
    .pin_d3 = Y5_GPIO_NUM,
    .pin_d2 = Y4_GPIO_NUM,
    .pin_d1 = Y3_GPIO_NUM,
    .pin_d0 = Y2_GPIO_NUM,

    .pin_vsync = VSYNC_GPIO_NUM,
    .pin_href  = HREF_GPIO_NUM,
    .pin_pclk  = PCLK_GPIO_NUM,

    .xclk_freq_hz = 20000000,
    .ledc_timer   = LEDC_TIMER_0,
    .ledc_channel = LEDC_CHANNEL_0,

    .pixel_format = PIXFORMAT_JPEG,
    .frame_size   = FRAMESIZE_QVGA,

    .jpeg_quality = 12,
    .fb_count     = 1,
    .fb_location  = CAMERA_FB_IN_PSRAM,
    .grab_mode    = CAMERA_GRAB_WHEN_EMPTY,
};

// ============================================================================
//  GLOBALS
// ============================================================================

static bool      debug_nn       = false;
static bool      is_initialised = false;

static uint8_t  *display_buf    = nullptr;   // 320x240 RGB888, annotated
static uint8_t  *inference_buf  = nullptr;   // 96x96   RGB888, model input

// Shared annotated JPEG, handed to the HTTP stream handler
static uint8_t          *shared_jpeg     = nullptr;
static size_t            shared_jpeg_len = 0;
static SemaphoreHandle_t jpeg_mutex      = nullptr;

static httpd_handle_t stream_httpd = NULL;

static bool          valve_is_open   = false;
static unsigned long valve_opened_at = 0;
static unsigned long frame_count     = 0;
static unsigned long spray_count     = 0;
static float         current_fps     = 0.0f;

static int roi_left_px_model  = 0;   // in 96px model space
static int roi_right_px_model = 0;
static int roi_left_px_disp   = 0;   // in 320px display space
static int roi_right_px_disp  = 0;

// ============================================================================
//  VALVE CONTROL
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
//  DRAWING PRIMITIVES  (buffer is BGR byte order)
// ============================================================================

static inline void drawPixel(int x, int y, uint8_t r, uint8_t g, uint8_t b) {
    if (x < 0 || y < 0 ||
        x >= EI_CAMERA_RAW_FRAME_BUFFER_COLS ||
        y >= EI_CAMERA_RAW_FRAME_BUFFER_ROWS) return;

    size_t i = ((size_t)y * EI_CAMERA_RAW_FRAME_BUFFER_COLS + x) * 3;
    display_buf[i + 0] = b;
    display_buf[i + 1] = g;
    display_buf[i + 2] = r;
}

static void drawVLine(int x, int y0, int y1, int thickness,
                      uint8_t r, uint8_t g, uint8_t b) {
    for (int t = 0; t < thickness; t++)
        for (int y = y0; y <= y1; y++)
            drawPixel(x + t, y, r, g, b);
}

static void drawHLine(int x0, int x1, int y, int thickness,
                      uint8_t r, uint8_t g, uint8_t b) {
    for (int t = 0; t < thickness; t++)
        for (int x = x0; x <= x1; x++)
            drawPixel(x, y + t, r, g, b);
}

static void drawRect(int x, int y, int w, int h, int thickness,
                     uint8_t r, uint8_t g, uint8_t b) {
    drawHLine(x, x + w, y,             thickness, r, g, b);
    drawHLine(x, x + w, y + h,         thickness, r, g, b);
    drawVLine(x,        y, y + h,      thickness, r, g, b);
    drawVLine(x + w,    y, y + h,      thickness, r, g, b);
}

static void drawCrosshair(int x, int y, int size,
                          uint8_t r, uint8_t g, uint8_t b) {
    drawHLine(x - size, x + size, y, 2, r, g, b);
    drawVLine(x, y - size, y + size, 2, r, g, b);
}

// ============================================================================
//  CAMERA
// ============================================================================

bool ei_camera_init(void) {
    if (is_initialised) return true;

    esp_err_t err = esp_camera_init(&camera_config);
    if (err != ESP_OK) {
        Serial.printf("ERROR: camera init failed with 0x%x\n", err);
        return false;
    }

    sensor_t *s = esp_camera_sensor_get();
    if (s->id.PID == OV3660_PID) {
        s->set_vflip(s, 1);
        s->set_brightness(s, 1);
        s->set_saturation(s, 0);
    }

    is_initialised = true;
    return true;
}

/**
 * Capture -> RGB888 into display_buf, then downscale a copy into inference_buf.
 * display_buf keeps the full-resolution frame so we can annotate it.
 */
bool captureFrame(void) {
    if (!is_initialised) return false;

    camera_fb_t *fb = esp_camera_fb_get();
    if (!fb) {
        Serial.println("ERROR: camera capture failed");
        return false;
    }

    bool ok = fmt2rgb888(fb->buf, fb->len, PIXFORMAT_JPEG, display_buf);
    esp_camera_fb_return(fb);

    if (!ok) {
        Serial.println("ERROR: JPEG -> RGB888 conversion failed");
        return false;
    }

    // Downscale into a SEPARATE buffer so display_buf stays full-res
    memcpy(inference_buf, display_buf,
           EI_CAMERA_RAW_FRAME_BUFFER_COLS *
           EI_CAMERA_RAW_FRAME_BUFFER_ROWS * 3);

    ei::image::processing::crop_and_interpolate_rgb888(
        inference_buf,
        EI_CAMERA_RAW_FRAME_BUFFER_COLS,
        EI_CAMERA_RAW_FRAME_BUFFER_ROWS,
        inference_buf,
        EI_CLASSIFIER_INPUT_WIDTH,
        EI_CLASSIFIER_INPUT_HEIGHT);

    return true;
}

static int ei_camera_get_data(size_t offset, size_t length, float *out_ptr) {
    size_t pixel_ix    = offset * 3;
    size_t pixels_left = length;
    size_t out_ptr_ix  = 0;

    while (pixels_left != 0) {
        out_ptr[out_ptr_ix] = (inference_buf[pixel_ix + 2] << 16) +
                              (inference_buf[pixel_ix + 1] << 8)  +
                               inference_buf[pixel_ix];
        out_ptr_ix++;
        pixel_ix += 3;
        pixels_left--;
    }
    return 0;
}

// ============================================================================
//  WEB SERVER
// ============================================================================

static const char *INDEX_HTML = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Ek Boond - Weed Detector</title>
  <style>
    :root { color-scheme: light dark; }
    body {
      margin: 0; padding: 24px;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
      background: #0d1117; color: #e6edf3;
      display: flex; flex-direction: column; align-items: center;
    }
    h1 { font-size: 20px; font-weight: 600; margin: 0 0 4px; }
    .sub { font-size: 13px; color: #8b949e; margin-bottom: 20px; }
    img {
      max-width: 100%; border-radius: 8px;
      border: 1px solid #30363d; image-rendering: pixelated;
      width: 640px;
    }
    .legend {
      margin-top: 18px; display: flex; gap: 20px; flex-wrap: wrap;
      justify-content: center; font-size: 13px;
    }
    .item { display: flex; align-items: center; gap: 7px; }
    .sw { width: 13px; height: 13px; border-radius: 3px; }
  </style>
</head>
<body>
  <h1>Ek Boond &mdash; Weed Detector</h1>
  <div class="sub">Live feed with centre-third ROI</div>
  <img src="/stream">
  <div class="legend">
    <div class="item"><div class="sw" style="background:#ffd400"></div>ROI boundary</div>
    <div class="item"><div class="sw" style="background:#22c55e"></div>Weed outside ROI</div>
    <div class="item"><div class="sw" style="background:#ef4444"></div>Weed in ROI &mdash; spraying</div>
  </div>
</body>
</html>
)rawliteral";

static esp_err_t index_handler(httpd_req_t *req) {
    httpd_resp_set_type(req, "text/html");
    return httpd_resp_send(req, INDEX_HTML, HTTPD_RESP_USE_STRLEN);
}

#define PART_BOUNDARY "123456789000000000000987654321"
static const char *STREAM_CONTENT_TYPE =
    "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char *STREAM_BOUNDARY = "\r\n--" PART_BOUNDARY "\r\n";
static const char *STREAM_PART =
    "Content-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n";

static esp_err_t stream_handler(httpd_req_t *req) {
    esp_err_t res = httpd_resp_set_type(req, STREAM_CONTENT_TYPE);
    if (res != ESP_OK) return res;

    httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");

    char part_buf[64];

    while (true) {
        if (xSemaphoreTake(jpeg_mutex, portMAX_DELAY) == pdTRUE) {
            if (shared_jpeg != nullptr && shared_jpeg_len > 0) {
                size_t hlen = snprintf(part_buf, sizeof(part_buf),
                                       STREAM_PART, shared_jpeg_len);

                res = httpd_resp_send_chunk(req, STREAM_BOUNDARY,
                                            strlen(STREAM_BOUNDARY));
                if (res == ESP_OK)
                    res = httpd_resp_send_chunk(req, part_buf, hlen);
                if (res == ESP_OK)
                    res = httpd_resp_send_chunk(req, (const char *)shared_jpeg,
                                                shared_jpeg_len);
            }
            xSemaphoreGive(jpeg_mutex);
        }

        if (res != ESP_OK) break;   // client disconnected
        vTaskDelay(30 / portTICK_PERIOD_MS);
    }
    return res;
}

void startWebServer(void) {
    httpd_config_t config = HTTPD_DEFAULT_CONFIG();
    config.server_port   = 80;
    config.ctrl_port     = 32768;
    config.max_uri_handlers = 4;

    httpd_uri_t index_uri = {
        .uri = "/", .method = HTTP_GET, .handler = index_handler, .user_ctx = NULL
    };
    httpd_uri_t stream_uri = {
        .uri = "/stream", .method = HTTP_GET, .handler = stream_handler, .user_ctx = NULL
    };

    if (httpd_start(&stream_httpd, &config) == ESP_OK) {
        httpd_register_uri_handler(stream_httpd, &index_uri);
        httpd_register_uri_handler(stream_httpd, &stream_uri);
        Serial.println("Web server started.");
    } else {
        Serial.println("ERROR: web server failed to start");
    }
}

// ============================================================================
//  SETUP
// ============================================================================

void setup() {
    Serial.begin(115200);

    // Valve pins first, closed state, before anything else
    pinMode(VALVE_IN1, OUTPUT);
    pinMode(VALVE_IN2, OUTPUT);
    valveClose();

    while (!Serial && millis() < 3000) { delay(10); }
    delay(500);

    // --- ROI boundaries ------------------------------------------------------
    roi_left_px_model  = (int)(EI_CLASSIFIER_INPUT_WIDTH * ROI_LEFT_FRACTION);
    roi_right_px_model = (int)(EI_CLASSIFIER_INPUT_WIDTH * ROI_RIGHT_FRACTION);
    roi_left_px_disp   = CROP_OFFSET_X + (int)(roi_left_px_model  * MODEL_TO_DISPLAY);
    roi_right_px_disp  = CROP_OFFSET_X + (int)(roi_right_px_model * MODEL_TO_DISPLAY);

    Serial.println();
    Serial.println("================================================");
    Serial.println("  Ek Boond - Weed-Sensing Sprayer  [STREAMING]");
    Serial.println("================================================");
    Serial.printf("  Model input : %d x %d\n",
                  EI_CLASSIFIER_INPUT_WIDTH, EI_CLASSIFIER_INPUT_HEIGHT);
    Serial.printf("  ROI (model) : x = %d to %d\n",
                  roi_left_px_model, roi_right_px_model);
    Serial.printf("  ROI (frame) : x = %d to %d\n",
                  roi_left_px_disp, roi_right_px_disp);
    Serial.printf("  Streaming   : %s\n", ENABLE_STREAMING ? "ON" : "OFF");
    Serial.println("================================================");
    Serial.println();

    // --- Buffers -------------------------------------------------------------
    size_t full_size = (size_t)EI_CAMERA_RAW_FRAME_BUFFER_COLS *
                       EI_CAMERA_RAW_FRAME_BUFFER_ROWS *
                       EI_CAMERA_FRAME_BYTE_SIZE;

    display_buf   = (uint8_t *)ps_malloc(full_size);
    inference_buf = (uint8_t *)ps_malloc(full_size);

    if (display_buf == nullptr || inference_buf == nullptr) {
        Serial.println("FATAL: could not allocate frame buffers.");
        Serial.println("       Enable PSRAM: Tools > PSRAM > OPI PSRAM");
        while (true) { delay(1000); }
    }

    jpeg_mutex = xSemaphoreCreateMutex();

    // --- Camera --------------------------------------------------------------
    if (!ei_camera_init()) {
        Serial.println("FATAL: camera init failed. Check the ribbon cable.");
        while (true) { delay(1000); }
    }

    // --- WiFi ----------------------------------------------------------------
#if ENABLE_STREAMING
    Serial.printf("Connecting to WiFi \"%s\"", WIFI_SSID);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    WiFi.setSleep(false);

    unsigned long wifi_start = millis();
    while (WiFi.status() != WL_CONNECTED && millis() - wifi_start < 20000) {
        delay(400);
        Serial.print(".");
    }
    Serial.println();

    if (WiFi.status() == WL_CONNECTED) {
        Serial.println();
        Serial.println("------------------------------------------------");
        Serial.print("  OPEN THIS ON YOUR LAPTOP:   http://");
        Serial.println(WiFi.localIP());
        Serial.println("------------------------------------------------");
        Serial.println();
        startWebServer();
    } else {
        Serial.println("WiFi failed. Detection will still run without video.");
    }
#endif

    Serial.println("Running.");
    Serial.println();
}

// ============================================================================
//  MAIN LOOP
// ============================================================================

void loop() {
    unsigned long loop_start = millis();
    frame_count++;

    // --- Capture -------------------------------------------------------------
    if (!captureFrame()) {
        valveClose();
        delay(100);
        return;
    }

    // --- Inference -----------------------------------------------------------
    ei::signal_t signal;
    signal.total_length = EI_CLASSIFIER_INPUT_WIDTH * EI_CLASSIFIER_INPUT_HEIGHT;
    signal.get_data     = &ei_camera_get_data;

    ei_impulse_result_t result = { 0 };
    EI_IMPULSE_ERROR err = run_classifier(&signal, &result, debug_nn);

    if (err != EI_IMPULSE_OK) {
        Serial.printf("ERROR: run_classifier returned %d\n", err);
        valveClose();
        return;
    }

    // --- Draw ROI bands ------------------------------------------------------
#if ENABLE_STREAMING
    drawVLine(roi_left_px_disp,  0, EI_CAMERA_RAW_FRAME_BUFFER_ROWS - 1,
              2, 255, 212, 0);
    drawVLine(roi_right_px_disp, 0, EI_CAMERA_RAW_FRAME_BUFFER_ROWS - 1,
              2, 255, 212, 0);
#endif

    // --- Examine detections --------------------------------------------------
    bool weed_in_centre = false;
    int  detections     = 0;
    int  centre_hits    = 0;

#if EI_CLASSIFIER_OBJECT_DETECTION == 1
    for (uint32_t i = 0; i < result.bounding_boxes_count; i++) {
        ei_impulse_result_bounding_box_t bb = result.bounding_boxes[i];
        if (bb.value < CONFIDENCE_THRESHOLD) continue;

        detections++;

        // FOMO gives a centroid cell; true centre is x + width/2
        int cx_model = bb.x + (bb.width  / 2);
        int cy_model = bb.y + (bb.height / 2);

        bool in_roi = (cx_model >= roi_left_px_model &&
                       cx_model <= roi_right_px_model);

        if (in_roi) { weed_in_centre = true; centre_hits++; }

#if ENABLE_STREAMING
        // Map model coords -> display coords
        int cx_disp = CROP_OFFSET_X + (int)(cx_model * MODEL_TO_DISPLAY);
        int cy_disp = CROP_OFFSET_Y + (int)(cy_model * MODEL_TO_DISPLAY);
        int box     = (int)(bb.width * MODEL_TO_DISPLAY);
        if (box < 20) box = 20;

        if (in_roi) {
            drawRect(cx_disp - box/2, cy_disp - box/2, box, box, 3, 239, 68, 68);
            drawCrosshair(cx_disp, cy_disp, 9, 239, 68, 68);
        } else {
            drawRect(cx_disp - box/2, cy_disp - box/2, box, box, 2, 34, 197, 94);
            drawCrosshair(cx_disp, cy_disp, 6, 34, 197, 94);
        }
#endif

        Serial.printf("  [%s] conf %.2f  centroid (%d, %d)  %s\n",
                      bb.label, bb.value, cx_model, cy_model,
                      in_roi ? "<<< CENTRE" : "outside");
    }
#endif

    // --- Valve decision ------------------------------------------------------
    if (weed_in_centre) {
        valveOpen();
    } else if (valve_is_open &&
               (millis() - valve_opened_at >= MIN_VALVE_OPEN_MS)) {
        valveClose();
    }

    // --- Spraying border on the frame ---------------------------------------
#if ENABLE_STREAMING
    if (valve_is_open) {
        drawRect(0, 0,
                 EI_CAMERA_RAW_FRAME_BUFFER_COLS - 5,
                 EI_CAMERA_RAW_FRAME_BUFFER_ROWS - 5,
                 4, 239, 68, 68);
    }

    // --- Encode and publish --------------------------------------------------
    uint8_t *jpg_buf = NULL;
    size_t   jpg_len = 0;

    if (fmt2jpg(display_buf,
                (size_t)EI_CAMERA_RAW_FRAME_BUFFER_COLS *
                        EI_CAMERA_RAW_FRAME_BUFFER_ROWS * 3,
                EI_CAMERA_RAW_FRAME_BUFFER_COLS,
                EI_CAMERA_RAW_FRAME_BUFFER_ROWS,
                PIXFORMAT_RGB888,
                JPEG_QUALITY,
                &jpg_buf, &jpg_len)) {

        if (xSemaphoreTake(jpeg_mutex, portMAX_DELAY) == pdTRUE) {
            if (shared_jpeg) free(shared_jpeg);
            shared_jpeg     = jpg_buf;
            shared_jpeg_len = jpg_len;
            xSemaphoreGive(jpeg_mutex);
        } else {
            free(jpg_buf);
        }
    }
#endif

    // --- Report --------------------------------------------------------------
    unsigned long elapsed = millis() - loop_start;
    if (elapsed > 0) current_fps = 1000.0f / (float)elapsed;

    if (detections > 0) {
        Serial.printf("Frame %lu | %d weed(s), %d centre | VALVE %s | %.1f fps | sprays %lu\n",
                      frame_count, detections, centre_hits,
                      valve_is_open ? "OPEN ***SPRAYING***" : "closed",
                      current_fps, spray_count);
        Serial.printf("          DSP %d ms | Inference %d ms | Loop %lu ms\n\n",
                      result.timing.dsp, result.timing.classification, elapsed);
    }
}
