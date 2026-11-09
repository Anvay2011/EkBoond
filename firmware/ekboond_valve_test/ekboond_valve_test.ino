/*
  Ek Boond - valve on/off test (XIAO ESP32S3)

  WIRING (L298N for now)
    XIAO D0 (GPIO1) -> L298N IN1
    L298N IN2       -> L298N GND
    L298N ENA       -> jumper ON
    Solenoid        -> L298N OUT1 / OUT2
    XIAO GND, L298N GND, LiPo - all common

  Same pin (D0) will drive the MOSFET gate later, so this code won't change.

  Board: XIAO_ESP32S3
*/

#define VALVE_PIN  D0      // GPIO1
#define ON_MS      2000    // valve open time
#define OFF_MS     3000    // valve closed time

void setup() {
  Serial.begin(115200);
  pinMode(VALVE_PIN, OUTPUT);
  digitalWrite(VALVE_PIN, LOW);   // valve closed at boot
  Serial.println("Ek Boond valve test started");
}

void loop() {
  Serial.println("Valve ON");
  digitalWrite(VALVE_PIN, HIGH);
  delay(ON_MS);

  Serial.println("Valve OFF");
  digitalWrite(VALVE_PIN, LOW);
  delay(OFF_MS);
}
