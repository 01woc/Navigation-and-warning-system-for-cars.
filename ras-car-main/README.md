# 🚗 RAS Car - Flutter Pi Dashboard

Flutter dashboard chạy trên Raspberry Pi với `flutter-pi`, build bằng Docker cross-compile.

## 📋 Yêu cầu

### Dev Machine
- Docker & Docker Compose
- Flutter SDK (cho `make dev`)
- SSH client
- `ffmpeg`, `v4l-utils` (cho camera trên Linux)

### Raspberry Pi
- Raspberry Pi 3B+ / 4 với Raspberry Pi OS **64-bit Lite**
- SSH enabled
- `flutter-pi` đã cài đặt
- `ffmpeg`, `v4l-utils` (cho camera)

## 🚀 Quick Start

```bash
# 1. Clone & cấu hình
cp .env.example .env     # Chỉnh PI_HOST, PI_USER nếu cần

# 2. Setup Pi lần đầu
make setup-ssh           # SSH key (không cần nhập password)
make setup               # Cài flutter-pi + dependencies trên Pi

# 3. Build → Deploy → Run
make all
```

## 🖥️ Phát triển trên Desktop

```bash
# Chạy trên Linux desktop để test UI (không cần Pi)
make dev
```

> Camera trên Linux cần `ffmpeg` và `v4l-utils`:
> ```bash
> sudo apt install ffmpeg v4l-utils
> ```

## 🔨 Build

```bash
make build-image         # Build Docker image (chỉ lần đầu)
make build               # Build release cho aarch64 (Docker)
make build-debug         # Build debug cho aarch64
```

## 🚀 Deploy

```bash
make deploy              # Rsync build → Pi
make push                # Build + Deploy (không chạy)
make all                 # Build + Deploy + Chạy luôn
```

## ▶️ Chạy / Dừng trên Pi

```bash
make run                 # Chạy release trên Pi (qua SSH)
make run-debug           # Chạy debug trên Pi
make stop                # Dừng app
make restart             # Dừng + Chạy lại
```

## ⚙️ Systemd Service (Auto-start khi boot)

```bash
make service-install     # Cài service + enable auto-start
make service-status      # Xem trạng thái service
make service-logs        # Xem log realtime
make service-restart     # Restart service
make service-uninstall   # Gỡ service
```

## 🖥️ Màn hình TFT (ILI9488 3.5")

Driver: `panel-mipi-dbi` (DRM, kernel-native) với định dạng **RGB666** (18-bit, full color).

### Sơ đồ nối dây

```
ILI9488 TFT 3.5"                    Raspberry Pi 3B+
┌─────────────┐                     ┌──────────────────────────┐
│             │                     │  ① ② ←── 5V (VCC)       │
│   VCC  ─────┼─────────────────────┤  ③ ④                    │
│   GND  ─────┼─────────────────────┤  ⑤ ⑥ ←── GND           │
│             │                     │  ⑦ ⑧                    │
│             │                     │  ⑨ ⑩                    │
│             │                     │  ⑪ ⑫                    │
│             │                     │  ⑬ ⑭                    │
│             │                     │  ⑮ ⑯                    │
│   LED  ─────┼─────────────────────┤  ① ←── 3.3V (Backlight) │
│   DC   ─────┼─────────────────────┤  ⑱ ←── GPIO24           │
│   MOSI ─────┼─────────────────────┤  ⑲ ←── GPIO10 (SPI0)    │
│             │                     │  ⑳ ⑳                    │
│   RESET─────┼─────────────────────┤  ⑳ ⑫ ←── GPIO25         │
│   SCK  ─────┼─────────────────────┤  ⑳ ⑳ ←── GPIO11 (SPI0)  │
│   CS   ─────┼─────────────────────┤  ⑳ ⑳ ←── GPIO8 (CE0)    │
│             │                     │                          │
└─────────────┘                     └──────────────────────────┘
```

| TFT Pin | Chức năng | Pi Pin | GPIO |
|---------|-----------|--------|------|
| **VCC** | Nguồn 5V | Pin 2 | — |
| **GND** | Mass | Pin 6 | — |
| **CS** | Chip Select (SPI) | Pin 24 | GPIO8 (CE0) |
| **RESET** | Reset màn hình | Pin 22 | GPIO25 |
| **DC/RS** | Data/Command | Pin 18 | GPIO24 |
| **SDI/MOSI** | SPI Data In | Pin 19 | GPIO10 |
| **SCK** | SPI Clock | Pin 23 | GPIO11 |
| **LED** | Backlight | Pin 1 | 3.3V |

> **Lưu ý:** Có thể thay đổi GPIO cho DC và RESET trong `.env` (`TFT_DC_PIN`, `TFT_RESET_PIN`).

### Setup TFT

```bash
make setup-tft           # Cài driver panel-mipi-dbi + RGB666 overlay
make pi-reboot           # Reboot để áp dụng
make tft-status          # Kiểm tra trạng thái (framebuffer, DRM, firmware)
make clean-setup-tft     # Gỡ driver (để cài lại)
```

### Cấu hình `.env`

```env
TFT_DC_PIN=24            # GPIO pin cho Data/Command
TFT_RESET_PIN=25         # GPIO pin cho Reset
```

### Chi tiết kỹ thuật

- **Driver:** `panel-mipi-dbi` (DRM/KMS kernel module)
- **Color:** RGB666 (18-bit) qua `format = "b6x2g6x2r6x2"` trong Device Tree
- **Firmware:** `/lib/firmware/panel.bin` (init sequence biên dịch bằng `mipi-dbi-cmd`)
- **Overlay:** Custom `/boot/overlays/ili9488.dtbo` (stock `mipi-dbi-spi` + RGB666)
- **SPI Speed:** 48MHz (`dtparam=speed=48000000`)
- **Boot console:** Hiển thị log boot trên TFT (`fbcon=map:1`)
- **MADCTL:** `0x20` (MV, landscape, no BGR — vì format đã là BGR)

### Touch Screen (XPT2046)

Touch dùng chung SPI bus với màn hình (CLK, MOSI, MISO) nhưng CS riêng (CE1).

| Touch Pin | Chức năng | Pi Pin | GPIO |
|-----------|-----------|--------|------|
| **T_CLK** | SPI Clock (chung) | Pin 23 | GPIO11 |
| **T_CS** | Chip Select | Pin 26 | GPIO7 (CE1) |
| **T_DIN** | SPI Data In (chung) | Pin 19 | GPIO10 |
| **T_DO** | SPI Data Out | Pin 21 | GPIO9 (MISO) |
| **T_IRQ** | Touch Interrupt | Pin 11 | GPIO17 |

> ⚠️ **Quan trọng:** T_CS **phải** nối Pin 26 (CE1), **không phải** Pin 24 (CE0 — đã dùng cho TFT). Nếu nối sai, TFT sẽ trắng màn hình do SPI bus bị conflict.

### Setup Touch

```bash
make setup-touch         # Cài driver XPT2046 + calibration
make pi-reboot           # Reboot để áp dụng
make clean-setup-touch   # Gỡ touch config
```

Cấu hình trong `.env`:

```env
TOUCH_CS=1               # SPI Chip Select (0=CE0, 1=CE1)
TOUCH_IRQ_PIN=17         # GPIO pin cho Touch IRQ
TOUCH_SPEED=50000        # SPI speed (Hz)
```

### Chi tiết kỹ thuật Touch

- **Driver:** `ads7846` (kernel module cho XPT2046/ADS7846)
- **Orientation:** `swapxy=1` (swap X/Y cho landscape)
- **Calibration:** libinput matrix `-1 0 1 0 -1 1` (mirror cả X và Y cho landscape)

## 🎨 Boot Customization

```bash
make boot-silent         # Tắt console output, boot thẳng vào app
make boot-splash         # Cài splash screen khi boot
make boot-revert         # Khôi phục boot bình thường
make pi-reboot           # Reboot Pi
```

## 📡 Monitoring

```bash
make status              # CPU, RAM, Disk, Temperature
make logs                # System logs (journalctl)
```

## 🔧 Cấu hình

Chỉnh file `.env`:

```env
PI_HOST=ras-car.local    # Hostname / IP của Pi
PI_USER=pi               # SSH user
PI_APP_DIR=/home/pi/ras-car  # Thư mục app trên Pi

# TFT Display (ILI9488 3.5" via panel-mipi-dbi RGB666)
TFT_DC_PIN=24
TFT_RESET_PIN=25
```

## 📁 Cấu trúc dự án

```
ras-car/
├── lib/
│   ├── main.dart                    # Entry point
│   ├── app.dart                     # App widget + theme
│   ├── screens/
│   │   ├── home_screen.dart         # Navigation controller
│   │   ├── map_screen.dart          # Bản đồ + tìm kiếm
│   │   ├── camera_screen.dart       # Camera preview (v4l2/ffmpeg)
│   │   └── settings_screen.dart     # Cấu hình camera, hệ thống
│   ├── services/
│   │   └── linux_camera_service.dart # v4l2 camera detection
│   ├── widgets/
│   │   ├── tap_scale_button.dart    # Nút nhấn có animation
│   │   └── virtual_keyboard.dart    # Bàn phím ảo
│   └── theme/
│       └── app_theme.dart           # Dark theme
├── scripts/
│   ├── setup-pi.sh                  # Setup ban đầu cho Pi
│   ├── setup-tft.sh                 # Setup TFT display (panel-mipi-dbi RGB666)
│   ├── setup-touch.sh               # Setup touch (XPT2046/ADS7846)
│   ├── setup-splash.sh              # Cài splash screen
│   ├── setup-silent-boot.sh         # Cấu hình silent boot
│   ├── flutter-pi-tft.sh            # Wrapper: auto-detect TFT DRM card
│   ├── ili9488.txt                  # ILI9488 init sequence (reference)
│   └── ras-car.service              # Systemd service file
├── Dockerfile                       # Cross-compile container
├── docker-compose.yml
├── Makefile
└── pubspec.yaml
```

## 🔄 Workflow

```
Dev Machine                        Raspberry Pi
┌───────────────┐                 ┌─────────────────┐
│  Flutter src   │                │   flutter-pi     │
│       +        │──── rsync ────▶│                  │
│  Docker build  │                │   RAS Car app    │
└───────────────┘                 └─────────────────┘
   make build                       make deploy
   make dev (local)                  make run
```

## 📦 Tất cả lệnh

| Lệnh | Mô tả |
|-------|--------|
| `make dev` | Chạy trên desktop Linux |
| `make build` | Build release (Docker) |
| `make build-debug` | Build debug |
| `make build-image` | Build Docker image |
| `make deploy` | Deploy tới Pi qua rsync |
| `make run` | Chạy release trên Pi |
| `make run-debug` | Chạy debug trên Pi |
| `make stop` | Dừng app trên Pi |
| `make restart` | Restart app |
| `make all` | Build + Deploy + Run |
| `make push` | Build + Deploy |
| `make status` | Trạng thái Pi |
| `make logs` | System logs |
| `make service-install` | Cài auto-start service |
| `make service-uninstall` | Gỡ service |
| `make service-status` | Trạng thái service |
| `make service-logs` | Log service |
| `make setup-tft` | Cài driver TFT (ILI9488) |
| `make tft-status` | Kiểm tra TFT |
| `make clean-setup-tft` | Gỡ driver TFT |
| `make boot-silent` | Silent boot |
| `make boot-splash` | Custom splash screen |
| `make boot-revert` | Khôi phục boot |
| `make pi-reboot` | Reboot Pi |
| `make clean` | Xóa build |
| `make clean-all` | Xóa tất cả + Docker |
| `make help` | Hiện trợ giúp |

