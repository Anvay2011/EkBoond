/*
 * ============================================================================
 *  Ek Boond — Sprayer Node   (camera stream + valve over WiFi)
 *  XIAO ESP32-S3 Sense + L298N + 12V solenoid
 * ============================================================================
 *
 *  WHAT THIS DOES
 *    - Makes its own WiFi hotspot
 *    - Streams live camera video (MJPEG)
 *    - Exposes an HTTP endpoint to open/close the solenoid valve
 *
 *    NO inference runs here. The laptop does detection and tells this board
 *    when to spray. This sketch is built on the capture sketch that already
 *    works reliably, so nothing that was crashing is present.
 *
 *  ENDPOINTS
 *    http://192.168.4.1/            status page
 *    http://192.168.4.1:81/stream   MJPEG video
 *    http://192.168.4.1/spray?on=1  open valve
 *    http://192.168.4.1/spray?on=0  close valve
 *    http://192.168.4.1/status      JSON state
 *
 *  SAFETY
 *    A watchdog closes the valve automatically if no command arrives for
 *    VALVE_TIMEOUT_MS. If the laptop crashes, WiFi drops, or the script is
 *    killed, the valve shuts instead of emptying the tank.
 *
 *  WIRING
 *    L298N IN1 -> D1 (GPIO2)   |  L298N IN2 -> D2 (GPIO3)
 *    L298N ENA -> jumper ON    |  L298N 5V  -> XIAO 5V pin (NOT 3V3)
 *    L298N GND -> XIAO GND     <-- COMMON GROUND MANDATORY
 *    L298N +12V -> LiPo +      |  L298N GND -> LiPo -
 *    Solenoid  -> OUT1 / OUT2
 *
 *  BOARD SETTINGS
 *    Board: XIAO_ESP32S3  |  PSRAM: OPI PSRAM  |  Partition: Huge APP
 * ============================================================================
 */

#include "esp_camera.h"
#include <WiFi.h>
#include "esp_http_server.h"

// ============================================================================
//  SETTINGS
// ============================================================================

static const char *WIFI_SSID = "YOUR_WIFI_NAME";
static const char *WIFI_PASS = "YOUR_WIFI_PASSWORD";

#define VALVE_IN1          D1        // GPIO2
#define VALVE_IN2          D2        // GPIO3

#define VALVE_TIMEOUT_MS   1500      // auto-close if no command in this window
#define FLIP_VERTICAL      1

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

static httpd_handle_t web_httpd    = NULL;   // port 80
static httpd_handle_t stream_httpd = NULL;   // port 81

static volatile bool          valve_is_open  = false;
static volatile unsigned long last_command   = 0;
static volatile unsigned long spray_count    = 0;
static volatile unsigned long command_count  = 0;

// ============================================================================
//  VALVE
// ============================================================================

void valveOpen() {
  if (!valve_is_open) {
    spray_count++;
    Serial.printf("[valve] OPEN   (spray #%lu)\n", spray_count);
  }
  digitalWrite(VALVE_IN1, HIGH);
  digitalWrite(VALVE_IN2, LOW);
  valve_is_open = true;
  last_command  = millis();
}

void valveClose() {
  if (valve_is_open) Serial.println("[valve] closed");
  digitalWrite(VALVE_IN1, LOW);
  digitalWrite(VALVE_IN2, LOW);
  valve_is_open = false;
}

// ============================================================================
//  STATUS PAGE
// ============================================================================

static const char INDEX_HTML[] = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ek Boond - Sprayer Node</title>
<style>
  body { font-family: system-ui, sans-serif; margin:0; padding:20px;
         background:#0d1117; color:#e6edf3; text-align:center; }
  h1 { font-size:20px; margin:0 0 4px; }
  .sub { font-size:13px; color:#8b949e; margin-bottom:18px; }
  img { width:100%; max-width:640px; border-radius:8px;
        border:1px solid #30363d; background:#000; }
  .row { margin:14px 0; display:flex; gap:10px; justify-content:center; }
  button { font-size:16px; padding:12px 22px; border:0;
           border-radius:9px; cursor:pointer; color:#fff; }
  #on  { background:#c0392b; }
  #off { background:#444; }
  .note { font-size:12px; color:#8b949e; margin-top:14px; line-height:1.6; }
  code { background:#161b22; padding:2px 6px; border-radius:4px; }
</style>
</head>
<body>
  <h1>Ek Boond &mdash; Sprayer Node</h1>
  <div class="sub">Camera + valve. Detection runs on the laptop.</div>
  <img id="s" alt="live feed">
  <div class="row">
    <button id="on">TEST SPRAY</button>
    <button id="off">STOP</button>
  </div>
  <div class="note">
    Run the detector with:<br>
    <code>python weed_detector.py</code>
  </div>
<script>
  document.getElementById('s').src = 'http://' + location.hostname + ':81/stream';
  document.getElementById('on').onclick  = () => fetch('/spray?on=1');
  document.getElementById('off').onclick = () => fetch('/spray?on=0');
</script>
</body>
</html>
)rawliteral";

// ============================================================================
//  HANDLERS
// ============================================================================

static esp_err_t index_handler(httpd_req_t *req) {
  httpd_resp_set_type(req, "text/html");
  return httpd_resp_send(req, INDEX_HTML, strlen(INDEX_HTML));
}

static esp_err_t spray_handler(httpd_req_t *req) {
  char query[32] = {0};
  char value[8]  = {0};
  bool want_open = false;

  if (httpd_req_get_url_query_str(req, query, sizeof(query)) == ESP_OK) {
    if (httpd_query_key_value(query, "on", value, sizeof(value)) == ESP_OK) {
      want_open = (value[0] == '1');
    }
  }

  command_count++;
  if (want_open) valveOpen();
  else           valveClose();

  last_command = millis();     // feed the watchdog on every command

  httpd_resp_set_type(req, "application/json");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  httpd_resp_set_hdr(req, "Cache-Control", "no-store");

  char body[64];
  int n = snprintf(body, sizeof(body), "{\"valve\":%s,\"sprays\":%lu}",
                   valve_is_open ? "true" : "false", spray_count);
  return httpd_resp_send(req, body, n);
}

static esp_err_t status_handler(httpd_req_t *req) {
  char body[128];
  int n = snprintf(body, sizeof(body),
                   "{\"valve\":%s,\"sprays\":%lu,\"commands\":%lu,\"uptime\":%lu}",
                   valve_is_open ? "true" : "false",
                   spray_count, command_count, millis() / 1000);

  httpd_resp_set_type(req, "application/json");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  httpd_resp_set_hdr(req, "Cache-Control", "no-store");
  return httpd_resp_send(req, body, n);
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
    camera_fb_t *fb = esp_camera_fb_get();
    if (!fb) { res = ESP_FAIL; break; }

    size_t hlen = snprintf(part_buf, sizeof(part_buf),
                           STREAM_PART, (unsigned)fb->len);
    res = httpd_resp_send_chunk(req, STREAM_BOUNDARY, strlen(STREAM_BOUNDARY));
    if (res == ESP_OK) res = httpd_resp_send_chunk(req, part_buf, hlen);
    if (res == ESP_OK) res = httpd_resp_send_chunk(req,
                                (const char *)fb->buf, fb->len);
    esp_camera_fb_return(fb);

    if (res != ESP_OK) break;   // browser closed the stream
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
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size   = FRAMESIZE_QVGA;    // 320x240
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
  if (s) s->set_vflip(s, FLIP_VERTICAL);
  return true;
}

// ============================================================================
//  WIFI + SERVERS
// ============================================================================

bool startWiFi() {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  Serial.printf("connecting to %s", WIFI_SSID);

  uint32_t start = millis();
  while (WiFi.status() != WL_CONNECTED) {
    if (millis() - start > 20000) {
      Serial.println("\n[error] WiFi timed out - check SSID/password, "
                     "and that the network is 2.4GHz (ESP32-S3 cannot see 5GHz)");
      return false;
    }
    delay(500);
    Serial.print(".");
  }

  WiFi.setSleep(false);
  Serial.println("\n------------------------------------------------");
  Serial.printf("  BOARD IP  : http://%s\n", WiFi.localIP().toString().c_str());
  Serial.println("------------------------------------------------\n");
  return true;
}

void startServers() {
  httpd_config_t config = HTTPD_DEFAULT_CONFIG();
  config.server_port      = 80;
  config.max_uri_handlers = 6;
  config.lru_purge_enable = true;

  httpd_uri_t index_uri  = {};
  index_uri.uri  = "/";        index_uri.method  = HTTP_GET; index_uri.handler  = index_handler;
  httpd_uri_t spray_uri  = {};
  spray_uri.uri  = "/spray";   spray_uri.method  = HTTP_GET; spray_uri.handler  = spray_handler;
  httpd_uri_t status_uri = {};
  status_uri.uri = "/status";  status_uri.method = HTTP_GET; status_uri.handler = status_handler;

  if (httpd_start(&web_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(web_httpd, &index_uri);
    httpd_register_uri_handler(web_httpd, &spray_uri);
    httpd_register_uri_handler(web_httpd, &status_uri);
    Serial.println("control server up on :80");
  } else {
    Serial.println("[error] control server failed to start");
  }

  // Stream on its own server so spray commands are never queued behind video
  config.server_port += 1;   // 81
  config.ctrl_port   += 1;

  httpd_uri_t stream_uri = {};
  stream_uri.uri = "/stream"; stream_uri.method = HTTP_GET; stream_uri.handler = stream_handler;

  if (httpd_start(&stream_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(stream_httpd, &stream_uri);
    Serial.println("stream server up on :81");
  } else {
    Serial.println("[error] stream server failed to start");
  }
}

// ============================================================================
//  SETUP / LOOP
// ============================================================================

void setup() {
  Serial.begin(115200);

  pinMode(VALVE_IN1, OUTPUT);
  pinMode(VALVE_IN2, OUTPUT);
  valveClose();

  delay(1500);
  Serial.println("\n=== Ek Boond - Sprayer Node ===");

  if (!psramFound()) {
    Serial.println("[error] PSRAM not found. Tools > PSRAM > OPI PSRAM.");
    while (true) delay(1000);
  }

  if (!initCamera()) { while (true) delay(1000); }
  if (!startWiFi())  { while (true) delay(1000); }
  startServers();

  Serial.printf("valve watchdog: %d ms\n", VALVE_TIMEOUT_MS);
  Serial.println("ready\n");
}

void loop() {
  // Watchdog: if the laptop stops talking to us, shut the valve.
  // Without this, a crashed script or a dropped WiFi link would leave
  // the solenoid open until the tank emptied.
  if (valve_is_open && (millis() - last_command > VALVE_TIMEOUT_MS)) {
    Serial.println("[watchdog] no command received - closing valve");
    valveClose();
  }
  delay(50);
}
