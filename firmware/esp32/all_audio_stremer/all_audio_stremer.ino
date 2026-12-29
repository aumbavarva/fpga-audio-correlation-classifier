
#include <Arduino.h>
#include <WiFi.h>
#include <WebServer.h>
#include "audio_clips.h"

// ==========================================
// WIFI CONFIGURATION
// ==========================================
const char* AP_SSID = "FPGA_Audio_Demo";
const char* AP_PASS = "12345678";

WebServer server(80);

// ==========================================
// PIN & UART CONFIGURATION
// ==========================================
#define FPGA_TX_PIN     17
#define FPGA_RX_PIN     16

#define BTN_CHIRP_1CH   13
#define BTN_GONG_1CH    12
#define BTN_HORN_4CH    14
#define BTN_CHIRP_4CH   27
#define BTN_SIREN_4CH   26
#define BTN_BUZZER_4CH  25
#define BTN_TOGGLE_RATE 33

// ==========================================
// AUDIO CLIP STRUCTURE
// ==========================================
struct AudioClip {
    const char* name;
    const int16_t* data;
    uint32_t len;
    uint8_t pin;
};

AudioClip clips[6] = {
    { "1-Ch Chirp (Target)",    chirp_1ch_data,  chirp_1ch_len,  BTN_CHIRP_1CH  },
    { "1-Ch Gong (Non-Target)", gong_1ch_data,   gong_1ch_len,   BTN_GONG_1CH   },
    { "4-Ch Horn (2s)",         horn_4ch_data,   horn_4ch_len,   BTN_HORN_4CH  },
    { "4-Ch Chirp (3s)",        chirp_4ch_data,  chirp_4ch_len,  BTN_CHIRP_4CH },
    { "4-Ch Siren (4s)",        siren_4ch_data,  siren_4ch_len,  BTN_SIREN_4CH },
    { "4-Ch Buzzer (5s)",       buzzer_4ch_data, buzzer_4ch_len, BTN_BUZZER_4CH}
};

// ==========================================
// RATE CONFIGURATION
// ==========================================
bool high_rate_mode = false;

uint32_t sample_period_us = 250;

void applyRateMode() {

    Serial2.end();

    if (!high_rate_mode) {

        sample_period_us = 250;

        Serial2.begin(
            115200,
            SERIAL_8N1,
            FPGA_RX_PIN,
            FPGA_TX_PIN
        );

        Serial.println(
            "[MODE] 4 kHz | 115200 baud | FPGA SW[1] = 0"
        );

    } else {

        sample_period_us = 125;

        Serial2.begin(
            921600,
            SERIAL_8N1,
            FPGA_RX_PIN,
            FPGA_TX_PIN
        );

        Serial.println(
            "[MODE] 8 kHz | 921600 baud | FPGA SW[1] = 1"
        );
    }
}

// ==========================================
// GET CLIP BY INDEX
// ==========================================
bool getClip(
    int index,
    const int16_t*& ptr,
    uint32_t& len
) {

    if (index < 0 || index >= 6) {
        return false;
    }

    ptr = clips[index].data;
    len = clips[index].len;

    return true;
}

// ==========================================
// STREAM AUDIO TO FPGA
// ==========================================
void streamClip(int idx) {

    if (idx < 0 || idx >= 6) {
        return;
    }

    const AudioClip& c = clips[idx];

    Serial.printf(
        "Streaming [%d] %s (%lu samples)...\n",
        idx + 1,
        c.name,
        (unsigned long)c.len
    );

    uint8_t buf[2];

    uint32_t next_t = micros();

    for (uint32_t i = 0; i < c.len; i++) {

        int16_t s = c.data[i];

        // Little-endian transmission
        buf[0] = (uint8_t)(s & 0xFF);
        buf[1] = (uint8_t)((s >> 8) & 0xFF);

        // Maintain sample timing
        while ((int32_t)(micros() - next_t) < 0) {
        }

        Serial2.write(buf, 2);

        next_t += sample_period_us;
    }

    Serial2.flush();

    Serial.println("Streaming completed.\n");
}

// ==========================================
// WEB DASHBOARD HTML
// ==========================================
const char HTML_PAGE[] PROGMEM = R"rawliteral(

<!DOCTYPE html>
<html>

<head>

<meta name="viewport"
content="width=device-width, initial-scale=1">

<title>FPGA Audio Dashboard</title>

<style>

body {
    font-family: Arial, sans-serif;
    text-align: center;
    background: #121212;
    color: #eee;
    padding: 15px;
}

h2 {
    margin-bottom: 5px;
}

.subtitle {
    color: #aaa;
    font-size: 14px;
}

button {
    display: block;
    width: 90%;
    max-width: 360px;
    margin: 12px auto;
    padding: 16px;
    font-size: 15px;
    font-weight: bold;
    border: none;
    border-radius: 9px;
    cursor: pointer;
}

button:disabled {
    opacity: 0.45;
}

.clip1 { background: #2196F3; color: white; }
.clip2 { background: #4CAF50; color: white; }
.clip3 { background: #FF9800; color: white; }
.clip4 { background: #9C27B0; color: white; }
.clip5 { background: #E91E63; color: white; }
.clip6 { background: #607D8B; color: white; }

.rate {
    background: #424242;
    color: white;
}

#status {
    margin: 20px auto;
    max-width: 360px;
    padding: 15px;
    border-radius: 8px;
    background: #222;
    color: #81C784;
    font-size: 14px;
}

#mode {
    color: #64B5F6;
    font-weight: bold;
}

</style>

</head>

<body>

<h2>FPGA Audio Correlator</h2>

<p class="subtitle">
ESP32 Wi-Fi Audio Streaming Dashboard
</p>

<p>
UART: <span id="mode">4 kHz | 115200 baud</span>
</p>

<button class="clip1" onclick="sendAndPlay(0)">
1-Ch Chirp (Target)
</button>

<button class="clip2" onclick="sendAndPlay(1)">
1-Ch Gong (Non-Target)
</button>

<button class="clip3" onclick="sendAndPlay(2)">
4-Ch Horn (2s)
</button>

<button class="clip4" onclick="sendAndPlay(3)">
4-Ch Chirp (3s)
</button>

<button class="clip5" onclick="sendAndPlay(4)">
4-Ch Siren (4s)
</button>

<button class="clip6" onclick="sendAndPlay(5)">
4-Ch Buzzer (5s)
</button>

<button class="rate" onclick="toggleRate()">
Toggle 4 kHz / 8 kHz
</button>

<div id="status">
Ready. Select an audio clip.
</div>

<script>

let audioCtx = null;
let isBusy = false;

// ==========================================
// UPDATE RATE DISPLAY
// ==========================================

async function refreshStatus() {

    try {

        const response = await fetch('/status');
        const data = await response.json();

        document.getElementById('mode').innerText =
            data.highRate
            ? '8 kHz | 921600 baud'
            : '4 kHz | 115200 baud';

    } catch(e) {
        console.log(e);
    }
}

// ==========================================
// PLAY AUDIO ON PHONE
// ==========================================

async function sendAndPlay(index) {

    if (isBusy) return;

    isBusy = true;

    const status = document.getElementById('status');

    const buttons = document.querySelectorAll('button');

    buttons.forEach(b => b.disabled = true);

    try {

        // Unlock Web Audio during user interaction
        if (!audioCtx) {
            audioCtx = new (
                window.AudioContext ||
                window.webkitAudioContext
            )();
        }

        if (audioCtx.state === 'suspended') {
            await audioCtx.resume();
        }

        status.innerText = 'Loading audio...';

        // Read current sampling rate
        const statusResponse = await fetch('/status');
        const mode = await statusResponse.json();

        // Fetch raw PCM audio
        const response = await fetch('/raw?clip=' + index);

        if (!response.ok) {
            throw new Error('Unable to load audio');
        }

        const rawBuffer = await response.arrayBuffer();

        // Read signed 16-bit little-endian PCM
        const view = new DataView(rawBuffer);

        const pcm = new Int16Array(rawBuffer.byteLength / 2);

        for (let i = 0; i < pcm.length; i++) {
            pcm[i] = view.getInt16(i * 2, true);
        }

        let audioBuffer;

        if (!mode.highRate) {

            // 4 kHz -> 8 kHz for phone playback
            audioBuffer = audioCtx.createBuffer(
                1,
                pcm.length * 2,
                8000
            );

            const channel = audioBuffer.getChannelData(0);

            for (let i = 0; i < pcm.length; i++) {

                const sample = pcm[i] / 32768.0;

                channel[2 * i] = sample;
                channel[2 * i + 1] = sample;
            }

        } else {

            // Direct 8 kHz playback
            audioBuffer = audioCtx.createBuffer(
                1,
                pcm.length,
                8000
            );

            const channel = audioBuffer.getChannelData(0);

            for (let i = 0; i < pcm.length; i++) {
                channel[i] = pcm[i] / 32768.0;
            }
        }

        // Start phone playback
        const source = audioCtx.createBufferSource();

        source.buffer = audioBuffer;

        source.connect(audioCtx.destination);

        source.start();

        status.innerText =
            'Playing on phone and streaming to FPGA...';

        // Trigger FPGA UART transmission
        const playResponse = await fetch('/play?clip=' + index);

        if (!playResponse.ok) {
            throw new Error('FPGA streaming request failed');
        }

        status.innerText = await playResponse.text();

    } catch(e) {

        status.innerText = 'Error: ' + e.message;

    } finally {

        isBusy = false;

        buttons.forEach(b => b.disabled = false);

        refreshStatus();
    }
}

// ==========================================
// TOGGLE RATE FROM DASHBOARD
// ==========================================

async function toggleRate() {

    if (isBusy) return;

    try {

        const response = await fetch('/rate');

        const message = await response.text();

        document.getElementById('status').innerText = message;

        refreshStatus();

    } catch(e) {

        document.getElementById('status').innerText =
            'Rate change failed: ' + e.message;
    }
}

// ==========================================
// INITIALIZE DASHBOARD
// ==========================================

refreshStatus();

setInterval(refreshStatus, 1500);

</script>

</body>
</html>

)rawliteral";

// ==========================================
// HTTP: ROOT DASHBOARD
// ==========================================
void handleRoot() {

    server.send_P(
        200,
        "text/html",
        HTML_PAGE
    );
}

// ==========================================
// HTTP: SEND RAW AUDIO TO PHONE
// ==========================================
void handleRaw() {

    int index = server.arg("clip").toInt();

    const int16_t* clip = nullptr;
    uint32_t len = 0;

    if (!getClip(index, clip, len)) {

        server.send(
            400,
            "text/plain",
            "Unknown clip"
        );

        return;
    }

    uint32_t bytes = len * sizeof(int16_t);

    server.setContentLength(bytes);

    server.send(
        200,
        "application/octet-stream",
        ""
    );

    WiFiClient client = server.client();

    client.write(
        (const uint8_t*)clip,
        bytes
    );
}

// ==========================================
// HTTP: STREAM AUDIO TO FPGA
// ==========================================
void handlePlay() {

    int index = server.arg("clip").toInt();

    if (index < 0 || index >= 6) {

        server.send(
            400,
            "text/plain",
            "Unknown clip"
        );

        return;
    }

    streamClip(index);

    server.send(
        200,
        "text/plain",
        String("Finished: ") + clips[index].name
    );
}

// ==========================================
// HTTP: CHANGE RATE
// ==========================================
void handleRate() {

    high_rate_mode = !high_rate_mode;

    applyRateMode();

    server.send(
        200,
        "text/plain",
        high_rate_mode
        ? "Changed to 8 kHz | 921600 baud"
        : "Changed to 4 kHz | 115200 baud"
    );
}

// ==========================================
// HTTP: GET CURRENT STATUS
// ==========================================
void handleStatus() {

    String json = "{";

    json += "\"highRate\":";
    json += high_rate_mode ? "true" : "false";

    json += ",\"baud\":";
    json += high_rate_mode ? "921600" : "115200";

    json += ",\"sampleRate\":";
    json += high_rate_mode ? "8000" : "4000";

    json += "}";

    server.send(
        200,
        "application/json",
        json
    );
}

// ==========================================
// SETUP
// ==========================================
void setup() {

    Serial.begin(115200);

    delay(200);

    // Configure physical buttons
    for (int i = 0; i < 6; i++) {
        pinMode(clips[i].pin, INPUT_PULLUP);
    }

    pinMode(BTN_TOGGLE_RATE, INPUT_PULLUP);

    // Configure UART
    applyRateMode();

    // Start Wi-Fi access point
    WiFi.mode(WIFI_AP);

    bool apStarted = WiFi.softAP(
        AP_SSID,
        AP_PASS
    );

    if (apStarted) {

        Serial.println("\nWi-Fi Access Point Started");

        Serial.print("SSID: ");
        Serial.println(AP_SSID);

        Serial.print("Password: ");
        Serial.println(AP_PASS);

        Serial.print("Dashboard URL: http://");
        Serial.println(WiFi.softAPIP());

    } else {

        Serial.println("Wi-Fi AP startup failed!");
    }

    // Register HTTP routes
    server.on("/", handleRoot);

    server.on("/raw", handleRaw);

    server.on("/play", handlePlay);

    server.on("/rate", handleRate);

    server.on("/status", handleStatus);

    server.begin();

    Serial.println("\n=== FPGA Audio Streamer Ready ===");

    Serial.println("Dashboard: http://192.168.4.1");

    Serial.println("Physical buttons and USB commands enabled.");
}

// ==========================================
// MAIN LOOP
// ==========================================
void loop() {

    // Handle incoming dashboard requests
    server.handleClient();

    // --------------------------------------
    // 1. PHYSICAL CLIP BUTTONS
    // --------------------------------------

    for (int i = 0; i < 6; i++) {

        if (digitalRead(clips[i].pin) == LOW) {

            delay(40);

            if (digitalRead(clips[i].pin) == LOW) {

                streamClip(i);

                while (digitalRead(clips[i].pin) == LOW) {
                    delay(10);
                }
            }
        }
    }

    // --------------------------------------
    // 2. PHYSICAL RATE TOGGLE BUTTON
    // --------------------------------------

    if (digitalRead(BTN_TOGGLE_RATE) == LOW) {

        delay(40);

        if (digitalRead(BTN_TOGGLE_RATE) == LOW) {

            high_rate_mode = !high_rate_mode;

            applyRateMode();

            while (digitalRead(BTN_TOGGLE_RATE) == LOW) {
                delay(10);
            }
        }
    }

    // --------------------------------------
    // 3. USB SERIAL MONITOR COMMANDS
    // --------------------------------------

    if (Serial.available()) {

        char cmd = Serial.read();

        if (cmd >= '1' && cmd <= '6') {

            streamClip(cmd - '1');

        } else if (cmd == 'b' || cmd == 'B') {

            high_rate_mode = !high_rate_mode;

            applyRateMode();
        }
    }
}
