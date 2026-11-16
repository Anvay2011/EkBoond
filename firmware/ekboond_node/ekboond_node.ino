/*
 * ============================================================================
 *  Ek Boond - product_v2 NODE FIRMWARE   (flash once, never edit again)
 *  Seeed XIAO ESP32-S3 Sense  +  L298N (or MOSFET later)  +  12V solenoid
 * ============================================================================
 *
 *  WHAT THIS BOARD DOES
 *    1. Streams live camera video over WiFi (MJPEG).
 *    2. Accepts simple HTTP commands to open / close the solenoid valve.
 *    NO detection runs here. The laptop does all the thinking.
 *
 *  WHY YOU SHOULD NEVER NEED TO EDIT THIS FILE AGAIN
 *    All the logic lives in the Python script. This board is a dumb pair of
 *    eyes and one switch. If STA WiFi fails it falls back to its own hotspot,
 *    so even a network change does not force a re-flash.
 *
 *  ENDPOINTS      (replace <ip> with the address printed on the Serial Monitor)
 *    http://<ip>/               status page with live view + manual buttons
 *    http://<ip>:81/stream      MJPEG video stream   <-- Python reads this
 *    http://<ip>/capture        one single JPEG frame
 *    http://<ip>/spray?on=1     open the valve
 *    http://<ip>/spray?on=0     close the valve
 *    http://<ip>/status         JSON state
 *    http://<ip>/selftest       camera fps with WiFi taken out of it
 *    http://<ip>/wifiscan       how crowded your 2.4GHz channel is
 *    http://<ip>/config?ap=1    become a hotspot instead (reboots).
 *                               Use this at the venue: a direct link
 *                               beats a crowded house/venue network.
 *    http://<ip>/config?framesize=QVGA&quality=14    change resolution LIVE
 *                               framesize: QQVGA QVGA CIF HVGA VGA SVGA
 *                               quality:   10 (best) .. 63 (worst)
 *                               also vflip=0|1 and hmirror=0|1
 *                               -> so resolution is a Python decision, not a re-flash
 *
 *  SAFETY (both are deliberate, do not remove)
 *    - WATCHDOG : the valve auto-closes if no command arrives for
 *                 VALVE_TIMEOUT_MS. If the laptop crashes, WiFi drops or you
 *                 Ctrl-C the script, the valve shuts instead of emptying
 *                 the tank. The Python script sends a heartbeat to hold it.
 *    - MAX OPEN : the valve force-closes after VALVE_MAX_OPEN_MS of being
 *                 continuously open, and latches shut until an explicit
 *                 "on=0" is received. Cheap solenoid coils overheat.
 *
 *  WIRING  (L298N now, MOSFET later - the pin does not change)
 *    XIAO 5V (VBUS) ---- L298N 5V terminal      (skip while on USB)
 *    XIAO GND       ---- L298N GND terminal     <-- COMMON GROUND, MANDATORY
 *    XIAO D0        ---- L298N IN1
 *    L298N IN2      ---- L298N GND
 *    L298N ENA jumper ON,  5V-EN jumper ON
 *    L298N +12V / GND ---- LiPo + / -
 *    Solenoid       ---- OUT1 / OUT2   (polarity does not matter)
 *    Optional: 10k from IN1 to GND, so the valve stays shut while booting.
 *
 *    When the MOSFET arrives, move ONLY the D0 wire to the gate and fit a
 *    flyback diode across the solenoid. This sketch stays exactly as it is.
 *
 *  ARDUINO IDE SETTINGS
 *    Board: XIAO_ESP32S3 | PSRAM: OPI PSRAM | USB CDC On Boot: Enabled
 *    Partition: "8M with spiffs (3MB APP/1.5MB SPIFFS)" or any scheme that is
 *               NOT labelled "No OTA" - wireless upload needs two app banks.
 *
 *  WIRELESS UPLOAD
 *    First flash must be over USB. After that, Tools > Port shows a network
 *    port "ekboond at <ip>". Password: CHANGE_ME_PASSWORD.
 * ============================================================================
 */

#include "esp_camera.h"
#include <WiFi.h>
#include <ArduinoOTA.h>
#include "esp_http_server.h"
#include <lwip/sockets.h>      // for TCP_NODELAY on the stream socket
#include <Update.h>           // for the browser/curl firmware upload
#include <Preferences.h>      // remembers the AP-mode choice across reboots

// ============================================================================
//  THE ONLY SETTINGS IN THIS FILE
// ============================================================================

static const char *WIFI_SSID = "YOUR_WIFI_NAME";       // your router / phone hotspot
static const char *WIFI_PASS = "YOUR_WIFI_PASSWORD";

// Used automatically if the WiFi above cannot be joined within 20 seconds.
static const char *AP_SSID   = "EkBoond-Node";
static const char *AP_PASS   = "CHANGE_ME_PASSWORD";    // board is then at 192.168.4.1

// Wireless upload. After the first USB flash you can upload over WiFi.
static const char *OTA_HOSTNAME = "ekboond";
static const char *OTA_PASSWORD = "CHANGE_ME_PASSWORD";

#define VALVE_PIN           D0        // GPIO1
#define VALVE_TIMEOUT_MS    1500      // auto-close if no command in this window
#define VALVE_MAX_OPEN_MS   8000      // hard limit on one continuous open
#define FLIP_VERTICAL       1         // camera is mounted upside down in the box
#define FRAME_SIZE          FRAMESIZE_QVGA  // 320x240 - see /config to change live
#define JPEG_QUALITY        12        // 10 = best, 63 = worst

// ============================================================================
//  CAMERA PINS - XIAO ESP32-S3 Sense (OV2640). Do not change.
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
//  VALVE STATE
// ============================================================================

// Transport options, switchable at runtime via /config so they can be A/B
// tested without a re-flash. Defaults are what is currently compiled in.
static volatile bool     optNoDelay   = true;   // TCP_NODELAY on the stream
static volatile bool     optOneWrite  = false;  // header+JPEG in ONE write
static uint32_t          currentXclk  = 20000000;
static char currentFramesize[8] = "QVGA";
static bool              forceAP      = false;  // persisted in NVS
static int               savedQuality = 12;
static Preferences       prefs;

// Everything tuned through /config is written to NVS and reloaded at boot.
// Without this, a power cycle at the venue silently puts the board back to
// 20 MHz and whatever the compiled defaults were - and the fps you measured
// the night before would not be the fps you get on stage.
static void loadSettings() {
  forceAP     = prefs.getBool("ap", false);
  currentXclk = prefs.getUInt("xclk", 20000000UL);
  savedQuality = prefs.getInt("q", 12);
  optNoDelay  = prefs.getBool("nodelay", true);
  optOneWrite = prefs.getBool("onewrite", false);

  prefs.getString("fs", currentFramesize, sizeof(currentFramesize));
  if (currentFramesize[0] == '\0') {
    strncpy(currentFramesize, "QVGA", sizeof(currentFramesize) - 1);
    currentFramesize[sizeof(currentFramesize) - 1] = '\0';
  }

  Serial.printf("[prefs] %s q%d xclk %lu nodelay %d onewrite %d ap %d\n",
                currentFramesize, savedQuality, (unsigned long)currentXclk,
                optNoDelay ? 1 : 0, optOneWrite ? 1 : 0, forceAP ? 1 : 0);
}

// Defined further down, next to the camera setup; declared here because
// /config needs to call it.
static bool reinitCamera(uint32_t xclk);

static volatile int      streamClients = 0;   // live /stream connections

// Worst-case timings since the last /status read. Reading /status clears
// them, so each poll answers "what was the worst frame in the last 2 s?".
// grab = waiting on the sensor.  send = waiting on the WiFi link.
// Whichever one spikes during a stall is the thing that stalled.
static volatile uint32_t maxGrabMs   = 0;
static volatile uint32_t maxSendMs   = 0;
static volatile uint32_t slowFrames  = 0;

static volatile uint32_t camFailures  = 0;   // frames the sensor refused to give
static volatile uint32_t streamDrops  = 0;   // times a stream connection died

static volatile bool     valveOpen    = false;
static volatile bool     overheatLock = false;   // cleared only by an on=0
static volatile uint32_t lastCommandMs = 0;
static volatile uint32_t valveOpenedMs = 0;

static void valveWrite(bool open) {
  digitalWrite(VALVE_PIN, open ? HIGH : LOW);
  if (open && !valveOpen) valveOpenedMs = millis();
  valveOpen = open;
}

static void valveCommand(bool open) {
  lastCommandMs = millis();
  if (!open) {
    overheatLock = false;       // an explicit close always clears the latch
    valveWrite(false);
    return;
  }
  if (overheatLock) return;     // refuse to re-open until told to close
  valveWrite(true);
}

// Called from loop(). Enforces both safety timers.
static void valveTick() {
  if (!valveOpen) return;
  uint32_t now = millis();
  if (now - lastCommandMs > VALVE_TIMEOUT_MS) {
    valveWrite(false);
    Serial.println("[watchdog] no command received - valve closed");
    return;
  }
  if (now - valveOpenedMs > VALVE_MAX_OPEN_MS) {
    valveWrite(false);
    overheatLock = true;
    Serial.println("[safety] max open time reached - valve latched shut");
  }
}

// ============================================================================
//  HTTP HELPERS
// ============================================================================

#define PART_BOUNDARY "ekboondframeboundary7391"
static const char *STREAM_CONTENT_TYPE =
    "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char *STREAM_BOUNDARY = "\r\n--" PART_BOUNDARY "\r\n";
static const char *STREAM_PART =
    "Content-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n";

#define ONEBUF_SIZE 49152
static uint8_t *oneBuf = NULL;        // allocated once, in PSRAM, never per frame

static httpd_handle_t controlServer = NULL;
static httpd_handle_t streamServer  = NULL;

static void addCors(httpd_req_t *req) {
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
}

// ---------------------------------------------------------------- /spray ---
static esp_err_t spray_handler(httpd_req_t *req) {
  char query[64];
  char value[8];
  int  on = -1;

  if (httpd_req_get_url_query_str(req, query, sizeof(query)) == ESP_OK) {
    if (httpd_query_key_value(query, "on", value, sizeof(value)) == ESP_OK) {
      on = atoi(value);
    }
  }

  addCors(req);
  if (on < 0) {
    httpd_resp_set_status(req, "400 Bad Request");
    httpd_resp_set_type(req, "text/plain");
    return httpd_resp_send(req, "use /spray?on=1 or /spray?on=0", -1);
  }

  valveCommand(on != 0);

  char body[96];
  int n = snprintf(body, sizeof(body),
                   "{\"valve\":%d,\"locked\":%s}",
                   valveOpen ? 1 : 0, overheatLock ? "true" : "false");
  httpd_resp_set_type(req, "application/json");
  return httpd_resp_send(req, body, n);
}


// ------------------------------------------------------------- /wifiscan ---
// RSSI says how LOUD your router is. It says nothing about how BUSY the
// channel is, and a busy 2.4 GHz channel is what makes throughput swing
// wildly from minute to minute while the signal stays strong. This counts
// the competing networks and shows how many share your channel.
// Scanning briefly interrupts the link, so do not call it mid-stream.

static esp_err_t wifiscan_handler(httpd_req_t *req) {
  int n = WiFi.scanNetworks();
  int perCh[15] = {0};
  int mine = WiFi.channel();

  for (int i = 0; i < n; i++) {
    int ch = WiFi.channel(i);
    if (ch >= 1 && ch <= 14) perCh[ch]++;
  }
  WiFi.scanDelete();

  char chans[96];
  int p = 0;
  for (int c = 1; c <= 13 && p < (int)sizeof(chans) - 8; c++) {
    p += snprintf(chans + p, sizeof(chans) - p, "%s%d", c == 1 ? "" : ",", perCh[c]);
  }

  char body[256];
  int len = snprintf(body, sizeof(body),
      "{\"networks\":%d,\"my_channel\":%d,\"on_my_channel\":%d,"
      "\"per_channel_1_to_13\":[%s],\"rssi\":%d}",
      n, mine, (mine >= 1 && mine <= 14) ? perCh[mine] : -1,
      chans, (int)WiFi.RSSI());

  addCors(req);
  httpd_resp_set_type(req, "application/json");
  return httpd_resp_send(req, body, len);
}

// ------------------------------------------------------------- /selftest ---
// Grabs frames as fast as the camera allows and throws them away. Nothing is
// sent over WiFi, so the number this returns is the CAMERA's ceiling alone.
// Compare it with the fps Python sees:
//   camera fast + stream slow  -> WiFi is the problem (antenna, congestion)
//   camera slow                -> resolution / quality / xclk is the problem
// Stop the stream before running this, or they compete for the sensor.

static esp_err_t selftest_handler(httpd_req_t *req) {
  const int N = 30;
  uint32_t t0 = millis();
  size_t total = 0;
  int ok = 0;

  for (int i = 0; i < N; i++) {
    camera_fb_t *fb = esp_camera_fb_get();
    if (!fb) break;
    total += fb->len;
    ok++;
    esp_camera_fb_return(fb);
  }

  uint32_t dt = millis() - t0;
  float fps = (dt > 0) ? (ok * 1000.0f / dt) : 0.0f;
  unsigned long avg = ok ? (unsigned long)(total / ok) : 0UL;

  char body[224];
  int n = snprintf(body, sizeof(body),
      "{\"frames\":%d,\"ms\":%lu,\"camera_fps\":%.1f,"
      "\"avg_bytes\":%lu,\"framesize\":\"%s\",\"rssi\":%d,"
      "\"est_kbps_needed\":%.0f}",
      ok, (unsigned long)dt, fps, avg, currentFramesize, (int)WiFi.RSSI(),
      fps * avg * 8.0f / 1000.0f);

  addCors(req);
  httpd_resp_set_type(req, "application/json");
  return httpd_resp_send(req, body, n);
}

// --------------------------------------------------------------- /config ---
// Lets the laptop change resolution and quality at runtime, so tuning the
// stream speed never means re-flashing this board.

static framesize_t parseFramesize(const char *s) {
  if (!strcasecmp(s, "QQVGA")) return FRAMESIZE_QQVGA;  // 160x120
  if (!strcasecmp(s, "QVGA"))  return FRAMESIZE_QVGA;   // 320x240
  if (!strcasecmp(s, "CIF"))   return FRAMESIZE_CIF;    // 400x296
  if (!strcasecmp(s, "HVGA"))  return FRAMESIZE_HVGA;   // 480x320
  if (!strcasecmp(s, "VGA"))   return FRAMESIZE_VGA;    // 640x480
  if (!strcasecmp(s, "SVGA"))  return FRAMESIZE_SVGA;   // 800x600
  return FRAMESIZE_INVALID;
}

static esp_err_t config_handler(httpd_req_t *req) {
  char query[128];
  char value[16];
  sensor_t *s = esp_camera_sensor_get();

  addCors(req);
  if (!s) {
    httpd_resp_set_status(req, "503 Service Unavailable");
    httpd_resp_set_type(req, "text/plain");
    return httpd_resp_send(req, "camera not initialised", -1);
  }

  if (httpd_req_get_url_query_str(req, query, sizeof(query)) == ESP_OK) {
    if (httpd_query_key_value(query, "framesize", value, sizeof(value)) == ESP_OK) {
      framesize_t fs = parseFramesize(value);
      if (fs != FRAMESIZE_INVALID) {
        s->set_framesize(s, fs);
        strncpy(currentFramesize, value, sizeof(currentFramesize) - 1);
        currentFramesize[sizeof(currentFramesize) - 1] = '\0';
        prefs.putString("fs", currentFramesize);
        Serial.printf("[config] framesize -> %s\n", currentFramesize);
      }
    }
    if (httpd_query_key_value(query, "quality", value, sizeof(value)) == ESP_OK) {
      int q = atoi(value);
      if (q >= 10 && q <= 63) {
        s->set_quality(s, q);
        savedQuality = q;
        prefs.putInt("q", q);
        Serial.printf("[config] quality -> %d\n", q);
      }
    }
    if (httpd_query_key_value(query, "vflip", value, sizeof(value)) == ESP_OK) {
      s->set_vflip(s, atoi(value) ? 1 : 0);
    }
    if (httpd_query_key_value(query, "hmirror", value, sizeof(value)) == ESP_OK) {
      s->set_hmirror(s, atoi(value) ? 1 : 0);
    }
    if (httpd_query_key_value(query, "ap", value, sizeof(value)) == ESP_OK) {
      // Persisted, then reboot: a direct board-to-laptop link removes the
      // router and most of the channel contention. This is the mode to use
      // at a venue, where the WiFi will be crowded.
      bool want = atoi(value) != 0;
      if (want != forceAP) {
        prefs.putBool("ap", want);
        Serial.printf("[config] AP mode -> %d, rebooting\n", want ? 1 : 0);
        httpd_resp_set_type(req, "text/plain");
        httpd_resp_send(req, want ? "AP mode on, rebooting - join EkBoond-Node, "
                                    "then use --host 192.168.4.1"
                                  : "AP mode off, rebooting - back on your WiFi", -1);
        delay(400);
        ESP.restart();
      }
    }
    if (httpd_query_key_value(query, "nodelay", value, sizeof(value)) == ESP_OK) {
      optNoDelay = atoi(value) != 0;
      prefs.putBool("nodelay", optNoDelay);
      Serial.printf("[config] nodelay -> %d\n", optNoDelay ? 1 : 0);
    }
    if (httpd_query_key_value(query, "onewrite", value, sizeof(value)) == ESP_OK) {
      optOneWrite = atoi(value) != 0;
      prefs.putBool("onewrite", optOneWrite);
      Serial.printf("[config] onewrite -> %d\n", optOneWrite ? 1 : 0);
    }
    if (httpd_query_key_value(query, "xclk", value, sizeof(value)) == ESP_OK) {
      uint32_t hz = (uint32_t)strtoul(value, NULL, 10);
      if (hz >= 6000000UL && hz <= 24000000UL && hz != currentXclk) {
        if (reinitCamera(hz)) prefs.putUInt("xclk", hz);
        s = esp_camera_sensor_get();      // the old pointer is now stale
      }
    }
  }
  if (!s) s = esp_camera_sensor_get();

  char body[224];
  int n = snprintf(body, sizeof(body),
                   "{\"framesize\":\"%s\",\"quality\":%d,\"vflip\":%d,"
                   "\"nodelay\":%d,\"onewrite\":%d,\"xclk\":%lu}",
                   currentFramesize,
                   s ? s->status.quality : -1,
                   s ? s->status.vflip : -1,
                   optNoDelay ? 1 : 0,
                   optOneWrite ? 1 : 0,
                   (unsigned long)currentXclk);
  httpd_resp_set_type(req, "application/json");
  return httpd_resp_send(req, body, n);
}

// --------------------------------------------------------------- /status ---
static esp_err_t status_handler(httpd_req_t *req) {
  char body[448];
  int n = snprintf(body, sizeof(body),
      "{\"valve\":%d,\"locked\":%s,\"ms_since_cmd\":%lu,\"rssi\":%d,\"heap\":%lu,"
      "\"framesize\":\"%s\",\"temp_c\":%.1f,\"uptime_s\":%lu,"
      "\"min_heap\":%lu,\"cam_fail\":%lu,\"stream_drops\":%lu,"
      "\"stream_clients\":%d,\"max_grab_ms\":%lu,\"max_send_ms\":%lu,"
      "\"slow_frames\":%lu}",
      valveOpen ? 1 : 0,
      overheatLock ? "true" : "false",
      (unsigned long)(millis() - lastCommandMs),
      (int)WiFi.RSSI(),
      (unsigned long)ESP.getFreeHeap(),
      currentFramesize,
      temperatureRead(),                        // on-die sensor, degrees C
      (unsigned long)(millis() / 1000UL),       // a drop here means it rebooted
      (unsigned long)ESP.getMinFreeHeap(),      // a falling floor means a leak
      (unsigned long)camFailures,
      (unsigned long)streamDrops,
      streamClients,
      (unsigned long)maxGrabMs,
      (unsigned long)maxSendMs,
      (unsigned long)slowFrames);

  // Cleared on read, so the next poll reports a fresh window rather than an
  // all-time maximum that never goes down again.
  maxGrabMs = 0;
  maxSendMs = 0;
  addCors(req);
  httpd_resp_set_type(req, "application/json");
  return httpd_resp_send(req, body, n);
}

// -------------------------------------------------------------- /capture ---
static esp_err_t capture_handler(httpd_req_t *req) {
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb) {
    httpd_resp_send_500(req);
    return ESP_FAIL;
  }
  addCors(req);
  httpd_resp_set_type(req, "image/jpeg");
  httpd_resp_set_hdr(req, "Content-Disposition", "inline; filename=frame.jpg");
  esp_err_t res = httpd_resp_send(req, (const char *)fb->buf, fb->len);
  esp_camera_fb_return(fb);
  return res;
}

// Shared by both upload routes. The valve is shut FIRST: the board is about
// to stop answering /spray and then reboot, so an energised coil would stay
// energised straight through. The camera is released because flash writes
// fighting camera DMA is a known cause of corrupt uploads.
static void prepareForUpdate(const char *who) {
  valveWrite(false);
  overheatLock = false;
  if (streamServer) { httpd_stop(streamServer); streamServer = NULL; }
  esp_camera_deinit();
  Serial.printf("\n[%s] update starting - valve closed, camera released\n", who);
}

// --------------------------------------------------------------- /update ---
// Second, independent way in. ArduinoOTA needs the IDE to discover the board
// over mDNS, which is unreliable on macOS. This one is a plain HTTP POST:
//
//   curl -X POST --data-binary @firmware.bin "http://<ip>/update?token=CHANGE_ME_PASSWORD"
//
// Having two routes matters: if one ever fails, the cable is still not needed.

static esp_err_t update_handler(httpd_req_t *req) {
  char query[96];
  char token[32] = {0};

  if (httpd_req_get_url_query_str(req, query, sizeof(query)) == ESP_OK) {
    httpd_query_key_value(query, "token", token, sizeof(token));
  }
  if (strcmp(token, OTA_PASSWORD) != 0) {
    httpd_resp_set_status(req, "403 Forbidden");
    httpd_resp_set_type(req, "text/plain");
    return httpd_resp_send(req, "bad or missing ?token=", -1);
  }

  int remaining = req->content_len;
  if (remaining <= 0) {
    httpd_resp_set_status(req, "400 Bad Request");
    httpd_resp_set_type(req, "text/plain");
    return httpd_resp_send(req, "no firmware in the request body", -1);
  }

  prepareForUpdate("update");

  if (!Update.begin(UPDATE_SIZE_UNKNOWN)) {
    Serial.printf("[update] begin failed: %s\n", Update.errorString());
    httpd_resp_set_status(req, "500 Internal Server Error");
    httpd_resp_set_type(req, "text/plain");
    httpd_resp_send(req, "Update.begin failed - is this an OTA partition?", -1);
    delay(300);
    ESP.restart();
    return ESP_FAIL;
  }

  Serial.printf("[update] receiving %d bytes\n", remaining);
  static char chunk[1460];
  int total = remaining;

  while (remaining > 0) {
    int got = httpd_req_recv(req, chunk,
                             remaining < (int)sizeof(chunk) ? remaining
                                                            : (int)sizeof(chunk));
    if (got == HTTPD_SOCK_ERR_TIMEOUT) continue;
    if (got <= 0) {
      Serial.println("\n[update] connection lost - aborting, OLD firmware kept");
      Update.abort();
      delay(300);
      ESP.restart();
      return ESP_FAIL;
    }
    if (Update.write((uint8_t *)chunk, got) != (size_t)got) {
      Serial.printf("\n[update] write failed: %s\n", Update.errorString());
      Update.abort();
      delay(300);
      ESP.restart();
      return ESP_FAIL;
    }
    remaining -= got;
    if ((total - remaining) % 65536 < 1460) {
      Serial.printf("\r[update] %d%%   ", ((total - remaining) * 100) / total);
    }
  }

  if (!Update.end(true)) {
    Serial.printf("\n[update] end failed: %s\n", Update.errorString());
    delay(300);
    ESP.restart();
    return ESP_FAIL;
  }

  Serial.println("\n[update] complete - rebooting into the new firmware");
  addCors(req);
  httpd_resp_set_type(req, "text/plain");
  httpd_resp_send(req, "OK - rebooting into the new firmware", -1);
  delay(500);
  ESP.restart();
  return ESP_OK;
}

// --------------------------------------------------------------- / (page) ---
static const char INDEX_HTML[] PROGMEM = R"HTML(
<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Ek Boond node</title>
<style>
 body{background:#111;color:#eee;font-family:system-ui,sans-serif;margin:0;padding:16px}
 h1{font-size:18px;margin:0 0 12px}
 img{width:100%;max-width:640px;border:1px solid #333;background:#000}
 button{font-size:16px;padding:10px 18px;margin:8px 8px 0 0;border:0;border-radius:6px;cursor:pointer}
 .on{background:#2e7d32;color:#fff}.off{background:#c62828;color:#fff}
 #s{font-family:ui-monospace,monospace;font-size:13px;margin-top:12px;color:#9e9e9e}
</style></head><body>
<h1>Ek Boond &mdash; sprayer node</h1>
<img id="v" alt="camera stream">
<div>
 <button class="on"  onclick="fetch('/spray?on=1')">Valve OPEN</button>
 <button class="off" onclick="fetch('/spray?on=0')">Valve CLOSE</button>
</div>
<div id="s">connecting...</div>
<script>
 document.getElementById('v').src='http://'+location.hostname+':81/stream';
 setInterval(async()=>{try{
   const r=await fetch('/status');const j=await r.json();
   document.getElementById('s').textContent=
     'valve='+(j.valve?'OPEN':'closed')+'  locked='+j.locked+
     '  ms_since_cmd='+j.ms_since_cmd+'  rssi='+j.rssi+'  heap='+j.heap;
 }catch(e){document.getElementById('s').textContent='status unavailable';}},1000);
</script>
</body></html>
)HTML";

static esp_err_t index_handler(httpd_req_t *req) {
  addCors(req);
  httpd_resp_set_type(req, "text/html");
  return httpd_resp_send(req, INDEX_HTML, strlen(INDEX_HTML));
}

// --------------------------------------------------------------- /stream ---
static esp_err_t stream_handler(httpd_req_t *req) {
  esp_err_t res = httpd_resp_set_type(req, STREAM_CONTENT_TYPE);
  if (res != ESP_OK) return res;
  addCors(req);

  // Nagle's algorithm holds back small writes waiting for more data, and the
  // receiver's delayed-ACK then waits for Nagle. Together they can add tens
  // of milliseconds PER FRAME, which caps the stream far below what the WiFi
  // link can actually carry. MJPEG wants every write on the wire at once.
  int sockfd = httpd_req_to_sockfd(req);
  if (sockfd >= 0) {
    int flag = optNoDelay ? 1 : 0;
    setsockopt(sockfd, IPPROTO_TCP, TCP_NODELAY, &flag, sizeof(flag));
  }

  streamClients++;
  Serial.printf("[stream] client connected (%d live)\n", streamClients);

  char partBuf[128];
  while (true) {
    // A single refused frame used to drop the whole connection, which the
    // laptop then had to notice and reconnect - seen as a freeze of a second
    // or more. Retry a few times instead; only give up if the sensor is
    // genuinely stuck.
    uint32_t tGrab0 = millis();
    camera_fb_t *fb = NULL;
    for (int attempt = 0; attempt < 4 && !fb; attempt++) {
      fb = esp_camera_fb_get();
      if (!fb) {
        camFailures++;
        delay(20);
      }
    }
    if (!fb) {
      streamDrops++;
      streamClients--;
      Serial.println("[camera] capture failed 4x - dropping this connection");
      return ESP_FAIL;
    }

    uint32_t grabMs = millis() - tGrab0;
    uint32_t tSend0 = millis();

    size_t hlen = snprintf(partBuf, sizeof(partBuf), "%s" "Content-Type: "
                           "image/jpeg\r\nContent-Length: %u\r\n\r\n",
                           STREAM_BOUNDARY, (unsigned)fb->len);

    // Two write modes, because which one is faster depends on the network
    // and cannot be reasoned out from here - measure it with --sweep.
    //   two-write : header, then the JPEG. No copying.
    //   one-write : both copied into one buffer and sent as a single chunk.
    //               One packet boundary fewer per frame, at the cost of a
    //               memcpy of the frame.
    if (optOneWrite && oneBuf && (hlen + fb->len) <= ONEBUF_SIZE) {
      memcpy(oneBuf, partBuf, hlen);
      memcpy(oneBuf + hlen, fb->buf, fb->len);
      res = httpd_resp_send_chunk(req, (const char *)oneBuf, hlen + fb->len);
    } else {
      res = httpd_resp_send_chunk(req, partBuf, hlen);
      if (res == ESP_OK) {
        res = httpd_resp_send_chunk(req, (const char *)fb->buf, fb->len);
      }
    }
    esp_camera_fb_return(fb);

    uint32_t sendMs = millis() - tSend0;
    if (grabMs > maxGrabMs) maxGrabMs = grabMs;
    if (sendMs > maxSendMs) maxSendMs = sendMs;
    if (grabMs + sendMs > 500) slowFrames++;

    if (res != ESP_OK) {
      streamDrops++;
      break;                       // client closed the connection
    }
  }

  streamClients--;
  Serial.printf("[stream] client gone (%d live)\n", streamClients);
  return res;
}

// ============================================================================
//  SETUP HELPERS
// ============================================================================

static camera_config_t camCfg = {};   // kept, so XCLK can be changed later

static bool startCamera() {
  camera_config_t &cfg = camCfg;
  cfg.ledc_channel = LEDC_CHANNEL_0;
  cfg.ledc_timer   = LEDC_TIMER_0;
  cfg.pin_d0       = Y2_GPIO_NUM;
  cfg.pin_d1       = Y3_GPIO_NUM;
  cfg.pin_d2       = Y4_GPIO_NUM;
  cfg.pin_d3       = Y5_GPIO_NUM;
  cfg.pin_d4       = Y6_GPIO_NUM;
  cfg.pin_d5       = Y7_GPIO_NUM;
  cfg.pin_d6       = Y8_GPIO_NUM;
  cfg.pin_d7       = Y9_GPIO_NUM;
  cfg.pin_xclk     = XCLK_GPIO_NUM;
  cfg.pin_pclk     = PCLK_GPIO_NUM;
  cfg.pin_vsync    = VSYNC_GPIO_NUM;
  cfg.pin_href     = HREF_GPIO_NUM;
  cfg.pin_sccb_sda = SIOD_GPIO_NUM;
  cfg.pin_sccb_scl = SIOC_GPIO_NUM;
  cfg.pin_pwdn     = PWDN_GPIO_NUM;
  cfg.pin_reset    = RESET_GPIO_NUM;
  cfg.xclk_freq_hz = currentXclk;
  cfg.pixel_format = PIXFORMAT_JPEG;
  {
    framesize_t fs = parseFramesize(currentFramesize);
    cfg.frame_size = (fs == FRAMESIZE_INVALID) ? FRAME_SIZE : fs;
  }
  cfg.jpeg_quality = savedQuality;
  cfg.fb_count     = 2;
  cfg.fb_location  = CAMERA_FB_IN_PSRAM;
  cfg.grab_mode    = CAMERA_GRAB_LATEST;

  if (!psramFound()) {
    Serial.println("[camera] PSRAM NOT FOUND - set Tools > PSRAM to 'OPI PSRAM'");
    return false;
  }

  esp_err_t err = esp_camera_init(&cfg);
  if (err != ESP_OK) {
    Serial.printf("[camera] init failed: 0x%x\n", err);
    return false;
  }

  sensor_t *s = esp_camera_sensor_get();
  if (s) {
#if FLIP_VERTICAL
    s->set_vflip(s, 1);
#endif
    s->set_brightness(s, 1);
  }
  return true;
}

// Changing XCLK means restarting the sensor. If the new clock does not take,
// the old one is restored, so a bad value cannot leave you without a camera.
static bool reinitCamera(uint32_t xclk) {
  uint32_t previous = currentXclk;
  esp_camera_deinit();
  camCfg.xclk_freq_hz = xclk;

  if (esp_camera_init(&camCfg) != ESP_OK) {
    Serial.printf("[camera] xclk %lu failed - restoring %lu\n",
                  (unsigned long)xclk, (unsigned long)previous);
    camCfg.xclk_freq_hz = previous;
    if (esp_camera_init(&camCfg) != ESP_OK) {
      Serial.println("[camera] restore ALSO failed - rebooting");
      delay(200);
      ESP.restart();
    }
    return false;
  }

  currentXclk = xclk;
  sensor_t *s = esp_camera_sensor_get();
  if (s) {
    framesize_t fs = parseFramesize(currentFramesize);
    if (fs != FRAMESIZE_INVALID) s->set_framesize(s, fs);
#if FLIP_VERTICAL
    s->set_vflip(s, 1);
#endif
  }
  Serial.printf("[camera] xclk now %lu Hz\n", (unsigned long)currentXclk);
  return true;
}

// 2.4 GHz channels are 20 MHz wide but spaced 5 MHz apart, so a network on
// channel 9 still interferes with channel 11. Counting only networks on the
// exact channel understates the damage, so each channel is scored by the
// networks within +/-2 channels of it, and the quietest wins.
static int pickBestChannel() {
  int n = WiFi.scanNetworks();
  int perCh[15] = {0};
  for (int i = 0; i < n; i++) {
    int ch = WiFi.channel(i);
    if (ch >= 1 && ch <= 14) perCh[ch]++;
  }
  WiFi.scanDelete();

  int best = 6, bestScore = 1 << 30;
  for (int c = 1; c <= 13; c++) {
    int score = 0;
    for (int k = c - 2; k <= c + 2; k++) {
      if (k >= 1 && k <= 13) score += perCh[k];
    }
    if (score < bestScore) { bestScore = score; best = c; }
  }
  Serial.printf("[wifi] scanned %d networks; quietest channel is %d "
                "(score %d)\n", n, best, bestScore);
  return best;
}

static void startAP() {
  WiFi.mode(WIFI_AP);
  // In STA mode this is set further down, but the AP path returned before
  // ever reaching it - so the radio has been dozing between beacons this
  // whole time. That alone can produce periodic multi-second stalls.
  WiFi.setSleep(false);
  int ch = pickBestChannel();
  WiFi.softAP(AP_SSID, AP_PASS, ch);
  Serial.printf("[wifi] hotspot on channel %d\n", ch);
  Serial.println("==========================================");
  Serial.printf("  JOIN   : %s   password: %s\n", AP_SSID, AP_PASS);
  Serial.printf("  PAGE   : http://%s/\n", WiFi.softAPIP().toString().c_str());
  Serial.printf("  PYTHON : python3 ekboond_detect.py --host %s\n",
                WiFi.softAPIP().toString().c_str());
  Serial.println("==========================================");
}

static void startWiFi() {
  if (forceAP) {
    Serial.println("[wifi] AP mode (set via /config?ap=1)");
    startAP();
    return;
  }
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  Serial.printf("[wifi] joining %s", WIFI_SSID);

  uint32_t start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 20000) {
    delay(400);
    Serial.print(".");
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    WiFi.setTxPower(WIFI_POWER_19_5dBm);     // maximum, costs nothing
    Serial.printf("[wifi] connected, RSSI %d dBm\n", (int)WiFi.RSSI());
    if (WiFi.RSSI() < -70) {
      Serial.println("[wifi] WEAK SIGNAL - fit the U.FL antenna or move closer");
    }
    Serial.println("==========================================");
    Serial.printf("  PAGE   : http://%s/\n", WiFi.localIP().toString().c_str());
    Serial.printf("  STREAM : http://%s:81/stream\n", WiFi.localIP().toString().c_str());
    Serial.printf("  PYTHON : python3 ekboond_detect.py --host %s\n",
                  WiFi.localIP().toString().c_str());
    Serial.println("==========================================");
    return;
  }

  Serial.println("[wifi] could not join - starting own hotspot instead");
  startAP();
}

static void startServers() {
  // --- control server on port 80 ---
  httpd_config_t cc = HTTPD_DEFAULT_CONFIG();
  cc.server_port      = 80;
  cc.ctrl_port        = 32768;
  cc.max_uri_handlers = 12;
  cc.recv_wait_timeout = 20;      // a firmware upload is slower than a click
  cc.send_wait_timeout = 20;

  httpd_uri_t u_index   = { "/",        HTTP_GET, index_handler,   NULL };
  httpd_uri_t u_spray   = { "/spray",   HTTP_GET, spray_handler,   NULL };
  httpd_uri_t u_status  = { "/status",  HTTP_GET, status_handler,  NULL };
  httpd_uri_t u_capture = { "/capture", HTTP_GET, capture_handler, NULL };
  httpd_uri_t u_config  = { "/config",  HTTP_GET, config_handler,  NULL };
  httpd_uri_t u_self    = { "/selftest", HTTP_GET, selftest_handler, NULL };
  httpd_uri_t u_update  = { "/update",  HTTP_POST, update_handler,  NULL };
  httpd_uri_t u_scan    = { "/wifiscan", HTTP_GET, wifiscan_handler, NULL };

  if (httpd_start(&controlServer, &cc) == ESP_OK) {
    httpd_register_uri_handler(controlServer, &u_index);
    httpd_register_uri_handler(controlServer, &u_spray);
    httpd_register_uri_handler(controlServer, &u_status);
    httpd_register_uri_handler(controlServer, &u_capture);
    httpd_register_uri_handler(controlServer, &u_config);
    httpd_register_uri_handler(controlServer, &u_self);
    httpd_register_uri_handler(controlServer, &u_update);
    httpd_register_uri_handler(controlServer, &u_scan);
  } else {
    Serial.println("[http] control server failed to start");
  }

  // --- stream server on port 81 (separate, so streaming never blocks /spray) ---
  httpd_config_t sc = HTTPD_DEFAULT_CONFIG();
  sc.server_port      = 81;
  sc.ctrl_port        = 32769;
  sc.max_open_sockets = 3;

  httpd_uri_t u_stream = { "/stream", HTTP_GET, stream_handler, NULL };

  if (httpd_start(&streamServer, &sc) == ESP_OK) {
    httpd_register_uri_handler(streamServer, &u_stream);
  } else {
    Serial.println("[http] stream server failed to start");
  }
}

// ============================================================================
//  WIRELESS UPLOAD (OTA)
// ============================================================================


//  Needs an OTA-capable partition scheme. Anything labelled "No OTA" will
//  compile but can never be updated wirelessly.
//
//  Arduino IDE: the board shows up under Tools > Port as a network port,
//  "ekboond at <ip>". Pick it and press Upload. Password: CHANGE_ME_PASSWORD.
//
//  If the network port does not appear (mDNS on macOS is unreliable), upload
//  by IP instead - see ota_upload.sh next to this sketch.

static void startOTA() {
  ArduinoOTA.setHostname(OTA_HOSTNAME);
  ArduinoOTA.setPassword(OTA_PASSWORD);

  ArduinoOTA.onStart([]() {
    prepareForUpdate("ota");
    if (controlServer) { httpd_stop(controlServer); controlServer = NULL; }
  });

  ArduinoOTA.onProgress([](unsigned int done, unsigned int total) {
    if (total) Serial.printf("\r[ota] %u%%   ", (done * 100) / total);
  });

  ArduinoOTA.onEnd([]() {
    Serial.println("\n[ota] complete - rebooting into the new firmware");
  });

  ArduinoOTA.onError([](ota_error_t err) {
    // A failed OTA leaves the old firmware intact in the other flash bank,
    // so a restart recovers. The camera is already deinitialised, hence
    // the reboot rather than trying to carry on.
    Serial.printf("\n[ota] error %u - rebooting into the OLD firmware\n", err);
    delay(200);
    ESP.restart();
  });

  ArduinoOTA.begin();
  Serial.printf("  OTA    : %s.local   password: %s\n", OTA_HOSTNAME, OTA_PASSWORD);
}

// ============================================================================
//  SETUP / LOOP
// ============================================================================

void setup() {
  // Valve first, before anything can go wrong, so it is never left floating.
  pinMode(VALVE_PIN, OUTPUT);
  digitalWrite(VALVE_PIN, LOW);

  Serial.begin(115200);
  delay(1500);
  Serial.println("\n=== Ek Boond node (product_v2) ===");

  prefs.begin("ekboond", false);
  loadSettings();

  // ORDER MATTERS. WiFi and OTA come up BEFORE the camera, so that if a
  // future firmware ever fails or hangs in camera init, the board is still
  // reachable for a wireless re-upload. Starting OTA last would mean one bad
  // build costs you the USB cable again.
  startWiFi();
  startOTA();

  if (!startCamera()) {
    Serial.println("[fatal] camera init failed - fix this before continuing");
    // Carry on anyway: OTA and /spray both still work.
  }

  startServers();

  // One allocation, at boot, in PSRAM. Allocating per frame is what corrupted
  // the heap in the older sketches.
  oneBuf = (uint8_t *)ps_malloc(ONEBUF_SIZE);
  if (!oneBuf) Serial.println("[mem] no PSRAM for one-write buffer; "
                              "onewrite mode will be ignored");

  lastCommandMs = millis();
  Serial.println("[ready]");
}

void loop() {
  ArduinoOTA.handle();
  valveTick();

  // If AP mode was switched on and nothing ever joined, the board would be
  // unreachable until someone found a USB cable. Give it three minutes, then
  // put it back on the normal WiFi by itself.
  if (forceAP) {
    static uint32_t apSince = millis();
    static bool everJoined = false;
    if (WiFi.softAPgetStationNum() > 0) everJoined = true;
    if (!everJoined && millis() - apSince > 180000UL) {
      Serial.println("[wifi] nobody joined the hotspot in 3 min - "
                     "reverting to normal WiFi");
      prefs.putBool("ap", false);
      delay(200);
      ESP.restart();
    }
  }


  // Report temperature once a minute, and shout if it climbs. This is here
  // so an overheating theory can be confirmed or ruled out with a number.
  static uint32_t lastTempMs = 0;
  if (millis() - lastTempMs > 60000) {
    lastTempMs = millis();
    float t = temperatureRead();
    Serial.printf("[health] %.1fC  heap %lu (min %lu)  camfail %lu  drops %lu\n",
                  t, (unsigned long)ESP.getFreeHeap(),
                  (unsigned long)ESP.getMinFreeHeap(),
                  (unsigned long)camFailures, (unsigned long)streamDrops);
    if (t > 80.0f) Serial.println("[health] RUNNING HOT - consider a heatsink");
  }

  delay(20);
}
