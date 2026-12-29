#include <WiFi.h>
#include <WebServer.h>
#include "audio_clip.h"

// ==========================================
// CONFIGURATION
// ==========================================
const char* AP_SSID = "FPGA_Audio_Demo";
const char* AP_PASS = "12345678";

#define FPGA_TX_PIN   17        // ESP32 GPIO17 -> Nexys A7 Pmod JA1 (Pin C17)
#define FPGA_RX_PIN   16        // Unused, required by Serial2.begin
#define BAUD_RATE     115200
#define SAMPLE_US     250       // 4 kHz sample period (250 us)

WebServer server(80);

// ==========================================
// HELPER: SELECT CLIP BY NAME
// ==========================================
bool getClip(const String& name, const int16_t*& ptr, int& len) {
    if (name == "full")   { ptr = clip_full;   len = clip_full_len;   return true; }
    if (name == "target") { ptr = clip_target; len = clip_target_len; return true; }
    if (name == "other")  { ptr = clip_other;  len = clip_other_len;  return true; }
    return false;
}

// ==========================================
// STREAM 16-BIT LITTLE-ENDIAN AUDIO TO FPGA
// ==========================================
void streamClip(const int16_t* clip, int len, const char* label) {
    Serial.printf("Streaming %s (%d samples at 4 kHz)...\n", label, len);

    // 10 ms silence pause triggers the FPGA's 2 ms idle-timeout byte resync
    delay(10);

    uint32_t next_time = micros();
    uint8_t bytes[2];

    for (int i = 0; i < len; i++) {
        while ((int32_t)(micros() - next_time) < 0) {}
        next_time += SAMPLE_US;

        int16_t s = clip[i];
        bytes[0] = (uint8_t)(s & 0xFF);         // Low byte first
        bytes[1] = (uint8_t)((s >> 8) & 0xFF);  // High byte second
        Serial2.write(bytes, 2);
    }

    Serial2.flush();
    Serial.println("Done.");
}

// ==========================================
// WEB INTERFACE (WITH PHONE AUDIO PLAYBACK)
// ==========================================
const char HTML_PAGE[] PROGMEM = R"rawliteral(
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>FPGA Correlator Streamer</title>
  <style>
    body { font-family: sans-serif; text-align: center; background: #121212; color: #eee; padding: 20px; }
    h2 { margin-bottom: 5px; }
    p  { color: #aaa; font-size: 14px; }
    button { display: block; width: 90%; max-width: 320px; margin: 14px auto; padding: 16px;
             font-size: 16px; font-weight: bold; border: none; border-radius: 8px; cursor: pointer; }
    .full   { background: #2196F3; color: white; }
    .target { background: #4CAF50; color: white; }
    .other  { background: #FF9800; color: white; }
    #status { margin-top: 20px; font-size: 15px; color: #81C784; }
  </style>
</head>
<body>
  <h2>FPGA Audio Correlator</h2>
  <p>4 kHz | 16-bit Signed | 115,200 Baud</p>

  <button class="full"   onclick="sendAndPlay('full')">Stream Full Test (Target + Other)</button>
  <button class="target" onclick="sendAndPlay('target')">Stream Target Only (Chirp)</button>
  <button class="other"  onclick="sendAndPlay('other')">Stream Non-Target Only (Gong)</button>

  <div id="status">Ready.</div>

  <script>
    let audioCtx = null;

    async function sendAndPlay(clipName) {
      const status = document.getElementById('status');

      // 1. Unlock Web Audio synchronously inside the button tap (required for iOS/Android)
      if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
      if (audioCtx.state === 'suspended') audioCtx.resume();

      status.innerText = 'Loading audio...';

      try {
        // 2. Fetch raw 16-bit PCM from ESP32 (~15 ms)
        const resp = await fetch('/raw?clip=' + clipName);
        const buf  = await resp.arrayBuffer();
        const pcm  = new Int16Array(buf);

        // 3. Upsample 2x (4 kHz -> 8 kHz) so all mobile browsers accept the sample rate
        const audioBuf = audioCtx.createBuffer(1, pcm.length * 2, 8000);
        const ch = audioBuf.getChannelData(0);
        for (let i = 0; i < pcm.length; i++) {
          const v = pcm[i] / 32768.0;
          ch[2 * i]     = v;
          ch[2 * i + 1] = v;
        }

        // 4. Play on phone speaker AND trigger FPGA UART stream simultaneously
        const src = audioCtx.createBufferSource();
        src.buffer = audioBuf;
        src.connect(audioCtx.destination);
        src.start(0);

        status.innerText = 'Playing & streaming to FPGA...';
        const playResp = await fetch('/play?clip=' + clipName);
        status.innerText = await playResp.text();
      } catch (e) {
        status.innerText = 'Error: ' + e.message;
      }
    }
  </script>
</body>
</html>
)rawliteral";

void handleRoot() {
    server.send_P(200, "text/html", HTML_PAGE);
}

// Sends raw 16-bit PCM bytes to the phone browser for local playback
void handleRaw() {
    const int16_t* clip = nullptr;
    int len = 0;
    if (!getClip(server.arg("clip"), clip, len)) {
        server.send(400, "text/plain", "Unknown clip");
        return;
    }
    server.setContentLength(len * 2);
    server.send(200, "application/octet-stream", "");
    WiFiClient client = server.client();
    client.write((const uint8_t*)clip, len * 2);
}

// Streams the clip over UART2 to the FPGA
void handlePlay() {
    String name = server.arg("clip");
    const int16_t* clip = nullptr;
    int len = 0;
    if (!getClip(name, clip, len)) {
        server.send(400, "text/plain", "Unknown clip");
        return;
    }
    streamClip(clip, len, name.c_str());
    server.send(200, "text/plain", "Finished: " + name);
}

void setup() {
    Serial.begin(115200);
    Serial2.begin(BAUD_RATE, SERIAL_8N1, FPGA_RX_PIN, FPGA_TX_PIN);

    WiFi.softAP(AP_SSID, AP_PASS);
    Serial.print("AP Started. Open http://");
    Serial.println(WiFi.softAPIP());

    server.on("/", handleRoot);
    server.on("/raw", handleRaw);
    server.on("/play", handlePlay);
    server.begin();
}

void loop() {
    server.handleClient();
}