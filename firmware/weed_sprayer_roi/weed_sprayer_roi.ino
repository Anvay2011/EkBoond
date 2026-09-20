/*
 * ============================================================================
 *  Ek Boond — Weed-Sensing Sprayer Module
 *  XIAO ESP32-S3 Sense + Edge Impulse FOMO + L298N + 12V solenoid valve
 * ============================================================================
 *
 *  WHAT IT DOES
 *    Captures a frame, runs the FOMO weed detector, and checks whether any
 *    detected weed centroid falls inside the CENTRE THIRD of the frame.
 *      - weed centroid inside centre third  -> valve OPEN
 *      - otherwise                          -> valve CLOSED
 *
 *  ROI LAYOUT (96 px wide input)
 *
 *      0            32            64            96
 *      |   OUTSIDE   |   CENTRE    |   OUTSIDE   |
 *      |  (ignored)  |  (SPRAY!)   |  (ignored)  |
 *
 *  WIRING
 *    L298N IN1   -> XIAO D1  (GPIO2)
 *    L298N IN2   -> XIAO D2  (GPIO3)
 *    L298N ENA   -> jumper ON (permanently enabled)
 *    L298N 5V    -> XIAO 5V pin      <-- NEVER the 3V3 pin
 *    L298N GND   -> XIAO GND         <-- COMMON GROUND IS MANDATORY
 *    L298N +12V  -> LiPo +
 *    L298N GND   -> LiPo -
 *    Solenoid    -> OUT1 / OUT2      (polarity irrelevant for a solenoid)
 *
 *  BOARD SETTINGS (Arduino IDE)
 *    Board:      XIAO_ESP32S3
 *    PSRAM:      OPI PSRAM          <-- REQUIRED, will crash without it
 *    Partition:  Huge APP (3MB No OTA/1MB SPIFFS)
 *
 *  NOTE ON FOMO
 *    FOMO does not output true bounding boxes. It outputs centroids on an
 *    8x8 grid, so bb.width / bb.height are just the grid cell size (12 px).
 *    Position is what matters, so we use the centroid: bb.x + bb.width/2.
 * ============================================================================
 */

#include <ekboond-weed-detector_inferencing.h>
#include "edge-impulse-sdk/dsp/image/image.hpp"
#include "esp_camera.h"

// ============================================================================
//  TUNABLE PARAMETERS
// ============================================================================

// --- Valve control pins -----------------------------------------------------
#define VALVE_IN1            D1      // GPIO2
#define VALVE_IN2            D2      // GPIO3

// --- Region of interest -----------------------------------------------------
// Centre third of the frame. Narrow this (e.g. 0.40 / 0.60) for tighter
// targeting, widen it (e.g. 0.25 / 0.75) for more margin.
#define ROI_LEFT_FRACTION    (1.0f / 3.0f)
#define ROI_RIGHT_FRACTION   (2.0f / 3.0f)

// --- Detection --------------------------------------------------------------
// FOMO's own threshold is 0.5 (baked into the model). This is an EXTRA filter
// on top — raise it if you get false sprays, lower it if you miss weeds.
#define CONFIDENCE_THRESHOLD 0.5f

// --- Anti-chatter -----------------------------------------------------------
// Minimum time the valve stays open once triggered. Stops the solenoid
// buzzing rapidly on/off when a weed sits right on the ROI boundary.
// Set to 0 to disable.
#define MIN_VALVE_OPEN_MS    120

// --- Debug ------------------------------------------------------------------
#define PRINT_TIMING         true    // print inference timing each frame
#define PRINT_NO_DETECTION   false   // print a line even when nothing found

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
    .frame_size   = FRAMESIZE_QVGA,   // 320x240, downscaled to 96x96 later

    .jpeg_quality = 12,
    .fb_count     = 1,
    .fb_location  = CAMERA_FB_IN_PSRAM,
    .grab_mode    = CAMERA_GRAB_WHEN_EMPTY,
};

// ============================================================================
//  GLOBALS
// ============================================================================

static bool          debug_nn        = false;   // set true to see DSP output
static bool          is_initialised  = false;
static uint8_t      *snapshot_buf    = nullptr;

static bool          valve_is_open   = false;
static unsigned long valve_opened_at = 0;
static unsigned long frame_count     = 0;
static unsigned long spray_count     = 0;

// ROI boundaries in pixels, computed once in setup()
static int roi_left_px  = 0;
static int roi_right_px = 0;

// ============================================================================
//  VALVE CONTROL
// ============================================================================

void valveOpen() {
    if (!valve_is_open) {
        spray_count++;
    }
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

    // OV3660-specific corrections (harmless on OV2640)
    if (s->id.PID == OV3660_PID) {
        s->set_vflip(s, 1);
        s->set_brightness(s, 1);
        s->set_saturation(s, 0);
    }

    is_initialised = true;
    return true;
}

void ei_camera_deinit(void) {
    if (esp_camera_deinit() != ESP_OK) {
        Serial.println("ERROR: camera deinit failed");
        return;
    }
    is_initialised = false;
}

/**
 * Capture a frame, convert JPEG -> RGB888, and resize to the model input size.
 */
bool ei_camera_capture(uint32_t img_width, uint32_t img_height, uint8_t *out_buf) {
    if (!is_initialised) {
        Serial.println("ERROR: camera is not initialised");
        return false;
    }

    camera_fb_t *fb = esp_camera_fb_get();
    if (!fb) {
        Serial.println("ERROR: camera capture failed");
        return false;
    }

    bool converted = fmt2rgb888(fb->buf, fb->len, PIXFORMAT_JPEG, snapshot_buf);
    esp_camera_fb_return(fb);

    if (!converted) {
        Serial.println("ERROR: JPEG -> RGB888 conversion failed");
        return false;
    }

    // Resize from QVGA (320x240) down to the model's 96x96 input
    if ((img_width != EI_CAMERA_RAW_FRAME_BUFFER_COLS) ||
        (img_height != EI_CAMERA_RAW_FRAME_BUFFER_ROWS)) {
        ei::image::processing::crop_and_interpolate_rgb888(
            out_buf,
            EI_CAMERA_RAW_FRAME_BUFFER_COLS,
            EI_CAMERA_RAW_FRAME_BUFFER_ROWS,
            out_buf,
            img_width,
            img_height);
    }

    return true;
}

/**
 * Edge Impulse signal callback — converts the RGB888 buffer into the
 * float format the classifier expects.
 */
static int ei_camera_get_data(size_t offset, size_t length, float *out_ptr) {
    size_t pixel_ix    = offset * 3;
    size_t pixels_left = length;
    size_t out_ptr_ix  = 0;

    while (pixels_left != 0) {
        out_ptr[out_ptr_ix] = (snapshot_buf[pixel_ix + 2] << 16) +
                              (snapshot_buf[pixel_ix + 1] << 8)  +
                               snapshot_buf[pixel_ix];
        out_ptr_ix++;
        pixel_ix += 3;
        pixels_left--;
    }
    return 0;
}

// ============================================================================
//  SETUP
// ============================================================================

void setup() {
    Serial.begin(115200);

    // --- Valve pins FIRST, closed state, before anything else can go wrong ---
    pinMode(VALVE_IN1, OUTPUT);
    pinMode(VALVE_IN2, OUTPUT);
    valveClose();

    // Give the serial monitor time to attach
    while (!Serial && millis() < 3000) { delay(10); }
    delay(500);

    // --- Compute ROI boundaries in pixels ------------------------------------
    roi_left_px  = (int)(EI_CLASSIFIER_INPUT_WIDTH * ROI_LEFT_FRACTION);
    roi_right_px = (int)(EI_CLASSIFIER_INPUT_WIDTH * ROI_RIGHT_FRACTION);

    Serial.println();
    Serial.println("============================================");
    Serial.println("  Ek Boond - Weed-Sensing Sprayer Module");
    Serial.println("============================================");
    Serial.printf("  Model input : %d x %d\n",
                  EI_CLASSIFIER_INPUT_WIDTH, EI_CLASSIFIER_INPUT_HEIGHT);
    Serial.printf("  Centre ROI  : x = %d to %d px\n", roi_left_px, roi_right_px);
    Serial.printf("  Confidence  : %.2f\n", CONFIDENCE_THRESHOLD);
    Serial.printf("  Min open    : %d ms\n", MIN_VALVE_OPEN_MS);
    Serial.println("============================================");
    Serial.println();

    // --- Allocate the frame buffer in PSRAM ----------------------------------
    snapshot_buf = (uint8_t *)ps_malloc(
        EI_CAMERA_RAW_FRAME_BUFFER_COLS *
        EI_CAMERA_RAW_FRAME_BUFFER_ROWS *
        EI_CAMERA_FRAME_BYTE_SIZE);

    if (snapshot_buf == nullptr) {
        Serial.println("FATAL: could not allocate frame buffer.");
        Serial.println("       Check that PSRAM is enabled: Tools > PSRAM > OPI PSRAM");
        while (true) { delay(1000); }
    }

    // --- Camera --------------------------------------------------------------
    if (!ei_camera_init()) {
        Serial.println("FATAL: camera init failed. Check the sensor ribbon cable.");
        while (true) { delay(1000); }
    }

    Serial.println("Camera ready. Starting detection...");
    Serial.println();
}

// ============================================================================
//  MAIN LOOP
// ============================================================================

void loop() {
    frame_count++;

    // --- Capture -------------------------------------------------------------
    if (!ei_camera_capture((size_t)EI_CLASSIFIER_INPUT_WIDTH,
                           (size_t)EI_CLASSIFIER_INPUT_HEIGHT,
                           snapshot_buf)) {
        Serial.println("Capture failed - closing valve as a precaution");
        valveClose();
        delay(100);
        return;
    }

    // --- Build the signal ----------------------------------------------------
    ei::signal_t signal;
    signal.total_length = EI_CLASSIFIER_INPUT_WIDTH * EI_CLASSIFIER_INPUT_HEIGHT;
    signal.get_data     = &ei_camera_get_data;

    // --- Run inference -------------------------------------------------------
    ei_impulse_result_t result = { 0 };
    EI_IMPULSE_ERROR err = run_classifier(&signal, &result, debug_nn);

    if (err != EI_IMPULSE_OK) {
        Serial.printf("ERROR: run_classifier returned %d\n", err);
        valveClose();
        return;
    }

    // --- Examine detections --------------------------------------------------
    bool weed_in_centre  = false;
    int  detections      = 0;
    int  centre_hits     = 0;

#if EI_CLASSIFIER_OBJECT_DETECTION == 1
    for (uint32_t i = 0; i < result.bounding_boxes_count; i++) {
        ei_impulse_result_bounding_box_t bb = result.bounding_boxes[i];

        // FOMO emits empty boxes for grid cells with no object
        if (bb.value < CONFIDENCE_THRESHOLD) continue;

        detections++;

        // FOMO gives a centroid cell; the true centre is x + width/2
        int centroid_x = bb.x + (bb.width  / 2);
        int centroid_y = bb.y + (bb.height / 2);

        bool in_roi = (centroid_x >= roi_left_px && centroid_x <= roi_right_px);

        if (in_roi) {
            weed_in_centre = true;
            centre_hits++;
        }

        Serial.printf("  [%s] conf %.2f  centroid (%d, %d)  %s\n",
                      bb.label,
                      bb.value,
                      centroid_x,
                      centroid_y,
                      in_roi ? "<<< CENTRE" : "outside");
    }
#endif

    // --- Decide valve state --------------------------------------------------
    if (weed_in_centre) {
        valveOpen();
    } else {
        // Respect the minimum-open time before closing again
        if (valve_is_open &&
            (millis() - valve_opened_at >= MIN_VALVE_OPEN_MS)) {
            valveClose();
        }
    }

    // --- Report --------------------------------------------------------------
    if (detections > 0) {
        Serial.printf("Frame %lu | %d weed(s), %d in centre | VALVE %s | sprays: %lu\n",
                      frame_count,
                      detections,
                      centre_hits,
                      valve_is_open ? "OPEN  ***SPRAYING***" : "closed",
                      spray_count);
#if PRINT_TIMING
        Serial.printf("           DSP %d ms | Inference %d ms\n",
                      result.timing.dsp, result.timing.classification);
#endif
        Serial.println();
    } else if (PRINT_NO_DETECTION) {
        Serial.printf("Frame %lu | no weeds | VALVE closed\n", frame_count);
    }
}
