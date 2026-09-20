/*
  Ek Boond - XIAO ESP32S3 Sense : WiFi capture (no SD card)

  The XIAO makes its own WiFi hotspot and serves a web page with:
    - a live camera feed
    - a CAPTURE button that downloads the photo straight to your phone/laptop
    - an AUTO mode that captures every few seconds

  The downloaded photo is the exact image the camera took (same resolution,
  same colours), which is what you want for training. A screenshot or a phone
  photo of the screen is NOT the same - it adds screen glare, scaling and blur.

  HOW TO USE
    1. Upload this sketch (Board: XIAO_ESP32S3, PSRAM: OPI PSRAM).
    2. Plug in the camera antenna if your board has one.
    3. On your phone/laptop, join WiFi  "EkBoond-Cam"  password  "CHANGE_ME_PASSWORD".
       (Your phone may say "no internet" - stay connected anyway.)
    4. Open  http://192.168.4.1  in the browser.
    5. Point the camera at the ground and tap CAPTURE.
       Photos land in your Downloads folder.

  If you would rather join your home WiFi instead of the XIAO's own hotspot,
  set USE_AP_MODE to 0 and fill in WIFI_SSID / WIFI_PASS. The IP address to open
  is then printed on Serial Monitor (115200 baud).
*/

#include "esp_camera.h"
#include <WiFi.h>
#include "esp_http_server.h"

// ---------- WiFi ----------
#define USE_AP_MODE 1                        // 1 = XIAO makes its own hotspot (works in a field)
static const char *AP_SSID   = "EkBoond-Cam";
static const char *AP_PASS   = "CHANGE_ME_PASSWORD";  // at least 8 characters
static const char *WIFI_SSID = "YOUR_WIFI_NAME";
static const char *WIFI_PASS = "YOUR_WIFI_PASSWORD";

// ---------- XIAO ESP32S3 Sense camera pins ----------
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

// ---------- Stream plumbing ----------
#define PART_BOUNDARY "ekboondframeboundary7391"
static const char *STREAM_CONTENT_TYPE = "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char *STREAM_BOUNDARY     = "\r\n--" PART_BOUNDARY "\r\n";
static const char *STREAM_PART         = "Content-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n";

static httpd_handle_t web_httpd    = NULL;   // port 80: page + capture
static httpd_handle_t stream_httpd = NULL;   // port 81: live stream

// ---------- Web page ----------
static const char INDEX_HTML[] = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ek Boond Camera</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 0; padding: 12px; background: #111; color: #eee; text-align: center; }
  h1 { font-size: 20px; margin: 4px 0 10px; }
  #stream { width: 100%; max-width: 640px; border-radius: 8px; background: #000; }
  .row { margin: 12px 0; display: flex; gap: 8px; justify-content: center; flex-wrap: wrap; }
  button { font-size: 18px; padding: 14px 22px; border: 0; border-radius: 10px; cursor: pointer; }
  #cap  { background: #2e9e4f; color: #fff; font-weight: bold; min-width: 160px; }
  #auto { background: #444; color: #fff; }
  #auto.on { background: #c0392b; }
  select { font-size: 16px; padding: 10px; border-radius: 8px; }
  #status { font-size: 15px; min-height: 20px; }
  #last { width: 120px; border-radius: 6px; margin-top: 6px; display: none; }
</style>
</head>
<body>
  <h1>Ek Boond - training photos</h1>
  <img id="stream" alt="live feed">
  <div class="row">
    <button id="folder">Choose folder</button>
  </div>
  <div class="row">
    <button id="cap">CAPTURE</button>
  </div>
  <div class="row">
    <button id="auto">AUTO: OFF</button>
    <select id="interval">
      <option value="1000">every 1 s</option>
      <option value="2000" selected>every 2 s</option>
      <option value="3000">every 3 s</option>
      <option value="5000">every 5 s</option>
    </select>
  </div>
  <div id="status">No folder chosen - photos will download normally</div>
  <img id="last" alt="last capture">

<script>
  const host = location.hostname;
  document.getElementById('stream').src = 'http://' + host + ':81/stream';

  let count = 0;
  let autoTimer = null;
  let busy = false;
  let lastUrl = null;
  let dirHandle = null;   // set once the user picks a folder (Chrome/Edge only)

  function stamp() {
    const d = new Date();
    const p = n => String(n).padStart(2, '0');
    return d.getFullYear() + p(d.getMonth() + 1) + p(d.getDate()) + '_' +
           p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds()) + '_' +
           String(d.getMilliseconds()).padStart(3, '0');
  }

  function setStatus(msg) { document.getElementById('status').textContent = msg; }

  // Lets you pick a real folder on disk once; every capture after that is
  // written straight into it with no per-photo download prompt.
  // Only Chrome / Edge support this (the File System Access API) - Safari
  // and Firefox will fall back to the normal Downloads-folder behaviour.
  async function chooseFolder() {
    if (!window.showDirectoryPicker) {
      setStatus('This browser can\'t pick a folder - use Chrome or Edge. Falling back to downloads.');
      return;
    }
    try {
      dirHandle = await window.showDirectoryPicker();
      setStatus('Saving to "' + dirHandle.name + '"  |  Photos taken: ' + count);
    } catch (e) {
      // user cancelled the picker - not an error
    }
  }

  async function saveBlob(blob, filename) {
    if (dirHandle) {
      const fileHandle = await dirHandle.getFileHandle(filename, { create: true });
      const writable = await fileHandle.createWritable();
      await writable.write(blob);
      await writable.close();
      return;
    }
    // fallback: normal browser download
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 5000);
  }

  async function capture() {
    if (busy) return;
    busy = true;
    try {
      const r = await fetch('/capture?t=' + Date.now(), { cache: 'no-store' });
      if (!r.ok) throw new Error('HTTP ' + r.status);
      const blob = await r.blob();
      const filename = 'ekboond_' + stamp() + '.jpg';

      await saveBlob(blob, filename);

      const previewUrl = URL.createObjectURL(blob);
      const last = document.getElementById('last');
      last.src = previewUrl;
      last.style.display = 'inline-block';
      if (lastUrl) setTimeout(u => URL.revokeObjectURL(u), 5000, lastUrl);
      lastUrl = previewUrl;

      count++;
      setStatus((dirHandle ? 'Saving to "' + dirHandle.name + '"' : 'Downloading') +
                '  |  Photos taken: ' + count);
    } catch (e) {
      setStatus('Capture failed (' + e.message + ') - check WiFi');
    }
    busy = false;
  }

  function toggleAuto() {
    const btn = document.getElementById('auto');
    if (autoTimer) {
      clearInterval(autoTimer);
      autoTimer = null;
      btn.textContent = 'AUTO: OFF';
      btn.classList.remove('on');
    } else {
      const ms = parseInt(document.getElementById('interval').value, 10);
      autoTimer = setInterval(capture, ms);
      btn.textContent = 'AUTO: ON';
      btn.classList.add('on');
    }
  }

  document.getElementById('folder').addEventListener('click', chooseFolder);
  document.getElementById('cap').addEventListener('click', capture);
  document.getElementById('auto').addEventListener('click', toggleAuto);
  document.getElementById('interval').addEventListener('change', () => {
    if (autoTimer) { toggleAuto(); toggleAuto(); }   // restart with new interval
  });
</script>
</body>
</html>
)rawliteral";

// ---------- Handlers ----------
static esp_err_t index_handler(httpd_req_t *req) {
  httpd_resp_set_type(req, "text/html");
  return httpd_resp_send(req, INDEX_HTML, strlen(INDEX_HTML));
}

static esp_err_t capture_handler(httpd_req_t *req) {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    Serial.println("[error] capture failed");
    httpd_resp_send_500(req);
    return ESP_FAIL;
  }
  httpd_resp_set_type(req, "image/jpeg");
  httpd_resp_set_hdr(req, "Content-Disposition", "inline; filename=capture.jpg");
  httpd_resp_set_hdr(req, "Cache-Control", "no-store");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  esp_err_t res = httpd_resp_send(req, (const char *)fb->buf, fb->len);
  Serial.printf("captured %u bytes\n", (unsigned)fb->len);
  esp_camera_fb_return(fb);
  return res;
}

static esp_err_t stream_handler(httpd_req_t *req) {
  char part_buf[64];
  esp_err_t res = httpd_resp_set_type(req, STREAM_CONTENT_TYPE);
  if (res != ESP_OK) return res;
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");

  while (true) {
    camera_fb_t *fb = esp_camera_fb_get();
    if (!fb) {
      Serial.println("[error] stream frame failed");
      res = ESP_FAIL;
      break;
    }
    size_t hlen = snprintf(part_buf, sizeof(part_buf), STREAM_PART, (unsigned)fb->len);
    res = httpd_resp_send_chunk(req, STREAM_BOUNDARY, strlen(STREAM_BOUNDARY));
    if (res == ESP_OK) res = httpd_resp_send_chunk(req, part_buf, hlen);
    if (res == ESP_OK) res = httpd_resp_send_chunk(req, (const char *)fb->buf, fb->len);
    esp_camera_fb_return(fb);
    if (res != ESP_OK) break;   // browser closed the stream
  }
  return res;
}

// ---------- Setup helpers ----------
bool initCamera() {
  camera_config_t config = {};
  config.ledc_channel  = LEDC_CHANNEL_0;
  config.ledc_timer    = LEDC_TIMER_0;
  config.pin_d0        = Y2_GPIO_NUM;
  config.pin_d1        = Y3_GPIO_NUM;
  config.pin_d2        = Y4_GPIO_NUM;
  config.pin_d3        = Y5_GPIO_NUM;
  config.pin_d4        = Y6_GPIO_NUM;
  config.pin_d5        = Y7_GPIO_NUM;
  config.pin_d6        = Y8_GPIO_NUM;
  config.pin_d7        = Y9_GPIO_NUM;
  config.pin_xclk      = XCLK_GPIO_NUM;
  config.pin_pclk      = PCLK_GPIO_NUM;
  config.pin_vsync     = VSYNC_GPIO_NUM;
  config.pin_href      = HREF_GPIO_NUM;
  config.pin_sccb_sda  = SIOD_GPIO_NUM;
  config.pin_sccb_scl  = SIOC_GPIO_NUM;
  config.pin_pwdn      = PWDN_GPIO_NUM;
  config.pin_reset     = RESET_GPIO_NUM;
  config.xclk_freq_hz  = 20000000;
  config.pixel_format  = PIXFORMAT_JPEG;
  config.frame_size    = FRAMESIZE_QVGA;   // 320x240 - same as the sprayer sketch uses
  config.jpeg_quality  = 10;
  config.fb_count      = 2;
  config.fb_location   = CAMERA_FB_IN_PSRAM;
  config.grab_mode     = CAMERA_GRAB_LATEST;

  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    Serial.printf("[error] camera init failed: 0x%x\n", err);
    return false;
  }

  sensor_t *s = esp_camera_sensor_get();
  if (s) {
    s->set_vflip(s, 1);     // flip vertically. Set to 0 to undo.
    // s->set_hflip(s, 1);  // uncomment if it also needs a horizontal (mirror) flip
  }
  return true;
}

bool startWiFi() {
#if USE_AP_MODE
  WiFi.mode(WIFI_AP);
  if (!WiFi.softAP(AP_SSID, AP_PASS)) {
    Serial.println("[error] could not start hotspot");
    return false;
  }
  Serial.printf("hotspot \"%s\" (password \"%s\")\n", AP_SSID, AP_PASS);
  Serial.printf("open http://%s\n", WiFi.softAPIP().toString().c_str());
#else
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  Serial.printf("connecting to %s", WIFI_SSID);
  uint32_t start = millis();
  while (WiFi.status() != WL_CONNECTED) {
    if (millis() - start > 20000) {
      Serial.println("\n[error] WiFi connect timed out - check name/password");
      return false;
    }
    delay(500);
    Serial.print(".");
  }
  Serial.printf("\nopen http://%s\n", WiFi.localIP().toString().c_str());
#endif
  WiFi.setSleep(false);   // smoother stream
  return true;
}

void startServers() {
  httpd_config_t config = HTTPD_DEFAULT_CONFIG();
  config.server_port = 80;

  httpd_uri_t index_uri = {};
  index_uri.uri      = "/";
  index_uri.method   = HTTP_GET;
  index_uri.handler  = index_handler;
  index_uri.user_ctx = NULL;

  httpd_uri_t capture_uri = {};
  capture_uri.uri      = "/capture";
  capture_uri.method   = HTTP_GET;
  capture_uri.handler  = capture_handler;
  capture_uri.user_ctx = NULL;

  if (httpd_start(&web_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(web_httpd, &index_uri);
    httpd_register_uri_handler(web_httpd, &capture_uri);
  } else {
    Serial.println("[error] web server failed to start");
  }

  // Stream runs on its own server so CAPTURE still works while the feed is open.
  config.server_port += 1;   // 81
  config.ctrl_port   += 1;

  httpd_uri_t stream_uri = {};
  stream_uri.uri      = "/stream";
  stream_uri.method   = HTTP_GET;
  stream_uri.handler  = stream_handler;
  stream_uri.user_ctx = NULL;

  if (httpd_start(&stream_httpd, &config) == ESP_OK) {
    httpd_register_uri_handler(stream_httpd, &stream_uri);
  } else {
    Serial.println("[error] stream server failed to start");
  }
}

void setup() {
  Serial.begin(115200);
  delay(1500);
  Serial.println("\n=== Ek Boond WiFi camera ===");

  if (!psramFound()) {
    Serial.println("[error] PSRAM not found. Set Tools > PSRAM > OPI PSRAM and re-upload.");
    while (true) delay(1000);
  }
  if (!initCamera()) {
    while (true) delay(1000);
  }
  if (!startWiFi()) {
    while (true) delay(1000);
  }
  startServers();
  Serial.println("ready");
}

void loop() {
  delay(1000);   // everything runs in the web server tasks
}
