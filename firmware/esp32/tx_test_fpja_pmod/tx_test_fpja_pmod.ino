
/*
 * ESP32 UART Transmitter
 *
 * Board: ESP32-WROOM-32D
 * UART: 115200 baud, 8-N-1
 *
 * GPIO17 = UART2 TX
 * GPIO16 = UART2 RX (unused in this test)
 *
 * Sends incrementing test bytes to Nexys A7 FPGA.
 * Prints reconstructed 16-bit samples for verification.
 */

#include <Arduino.h>

#define UART_TX_PIN 17
#define UART_RX_PIN 16
#define BAUD_RATE 115200

// ==========================================
// GLOBAL VARIABLES
// ==========================================

uint8_t counter = 0x41;

uint8_t lowByte = 0;
bool firstByte = true;

uint32_t sampleCount = 0;

// ==========================================
// SETUP
// ==========================================

void setup()
{
    // USB serial for debugging
    Serial.begin(115200);

    // Initialize hardware UART2
    Serial2.begin(
        BAUD_RATE,
        SERIAL_8N1,
        UART_RX_PIN,
        UART_TX_PIN
    );

    Serial.println("ESP32 UART transmitter started");
    Serial.println("Baud rate: 115200");
    Serial.println("Format: 8-N-1");
    Serial.println("--------------------------------");
}

// ==========================================
// MAIN LOOP
// ==========================================

void loop()
{
    // Generate next byte
    uint8_t txByte = counter++;

    // Transmit byte to FPGA
    Serial2.write(txByte);

    // Combine every two transmitted bytes
    if (firstByte)
    {
        lowByte = txByte;
        firstByte = false;
    }
    else
    {
        uint8_t highByte = txByte;

        uint16_t sample =
            ((uint16_t)highByte << 8) | lowByte;

        // Print reconstructed 16-bit sample
        Serial.printf(
            "Sample %lu : %d (0x%04X)\n",
            (unsigned long)++sampleCount,
            (int16_t)sample,
            sample
        );

        firstByte = true;
    }

    delay(100);
}
