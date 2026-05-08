# =============================================================================
# RAS Car - Makefile
# Build, deploy, and manage Flutter Pi app on Raspberry Pi
# =============================================================================

# Load .env if exists
-include .env

# Defaults
PI_HOST        ?= ras-car.local
PI_USER        ?= pi
PI_APP_DIR     ?= /home/$(PI_USER)/ras-car
BUILD_DIR      = build/flutter_assets
DOCKER_IMAGE   = ras-car-builder

.PHONY: help build build-debug deploy run stop restart all clean setup logs \
       service-install service-uninstall service-status service-logs \
       boot-splash boot-splash-reset boot-silent boot-revert \
       desktop-enable desktop-disable desktop-status \
       setup-tft tft-status clean-setup-tft \
       setup-touch clean-setup-touch

# ─── Help ────────────────────────────────────────────────────────────────────

help: ## Show this help
	@echo ""
	@echo "  RAS Car - Flutter Pi Makefile"
	@echo "  ─────────────────────────────"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'
	@echo ""

# ─── Dev ─────────────────────────────────────────────────────────────────────

dev: ## Run app on desktop (Linux) for UI testing
	flutter run -d linux

# ─── Build ───────────────────────────────────────────────────────────────────

build: ## Build release app (Docker)
	@echo "🔨 Building release for aarch64..."
	docker compose run --rm build
	@echo "✅ Build output: $(BUILD_DIR)/"

build-debug: ## Build debug app (Docker)
	@echo "🔨 Building debug for aarch64..."
	docker compose run --rm build-debug

build-image: ## Build Docker image (first time / update)
	@echo "🐳 Building Docker image..."
	docker compose build

# ─── Deploy ──────────────────────────────────────────────────────────────────

deploy: ## Deploy app to Raspberry Pi via rsync
	@echo "🚀 Deploying to $(PI_USER)@$(PI_HOST):$(PI_APP_DIR)..."
	@ssh $(PI_USER)@$(PI_HOST) "mkdir -p $(PI_APP_DIR)"
	rsync -avz --delete --info=progress2 \
		$(BUILD_DIR)/ \
		$(PI_USER)@$(PI_HOST):$(PI_APP_DIR)/
	@echo "✅ Deployed to $(PI_HOST)"

# ─── Run / Stop ──────────────────────────────────────────────────────────────

run: ## Run app on Raspberry Pi (SSH)
	@echo "▶️  Starting flutter-pi on $(PI_HOST)..."
	ssh -t $(PI_USER)@$(PI_HOST) "flutter-pi --release $(PI_APP_DIR)"

run-debug: ## Run app in debug mode on Pi
	ssh -t $(PI_USER)@$(PI_HOST) "flutter-pi $(PI_APP_DIR)"

stop: ## Stop flutter-pi on Raspberry Pi
	@echo "⏹️  Stopping flutter-pi on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "pkill -f flutter-pi || true"
	@echo "✅ Stopped"

restart: stop run ## Restart app on Pi

# ─── Combo ───────────────────────────────────────────────────────────────────

all: build deploy run ## Build + Deploy + Run

push: build deploy ## Build + Deploy (no run)
	@echo "✅ App pushed to $(PI_HOST)"

# ─── Setup ───────────────────────────────────────────────────────────────────

setup: ## Setup Raspberry Pi (install flutter-pi deps)
	@echo "📦 Setting up $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) 'bash -s' < scripts/setup-pi.sh
	@echo "✅ Pi setup complete. Reboot recommended."

setup-ssh: ## Setup passwordless SSH to Pi
	@echo "🔑 Copying SSH key to $(PI_USER)@$(PI_HOST)..."
	ssh-copy-id $(PI_USER)@$(PI_HOST)
	@echo "✅ SSH key installed"

setup-tft: ## Setup ILI9488 3.5" TFT display on Pi
	@echo "🖥️  Installing TFT display driver on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		export TFT_DC_PIN=$(TFT_DC_PIN); \
		export TFT_RESET_PIN=$(TFT_RESET_PIN); \
		bash -s" < scripts/setup-tft.sh
	@echo "✅ TFT setup complete. Reboot Pi: make pi-reboot"

tft-status: ## Check TFT display driver status on Pi
	@ssh $(PI_USER)@$(PI_HOST) "\
		echo '── panel-mipi-dbi ──'; \
		cat /proc/fb 2>/dev/null; \
		echo ''; \
		echo '── Framebuffers ──'; \
		ls /dev/fb* 2>/dev/null || echo 'no framebuffers'; \
		echo ''; \
		echo '── DRM devices ──'; \
		ls /dev/dri/ 2>/dev/null || echo 'no DRM devices'; \
		echo ''; \
		echo '── Firmware ──'; \
		ls -la /lib/firmware/panel.bin 2>/dev/null || echo 'no firmware'; \
		echo ''; \
		echo '── Overlay ──'; \
		ls -la /boot/overlays/ili9488.dtbo 2>/dev/null || echo 'no custom overlay'; \
		echo ''; \
		echo '── dmesg (panel) ──'; \
		dmesg | grep -i 'panel-mipi-dbi' | tail -5; \
	"

clean-setup-tft: ## Remove TFT display driver from Pi (for re-install)
	@echo "🧹 Cleaning TFT driver on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		sudo rm -f /boot/overlays/ili9488.dtbo; \
		sudo rm -f /lib/firmware/panel.bin; \
		sudo rm -f /usr/local/bin/mipi-dbi-cmd; \
		sudo rm -f /usr/local/bin/fbcp-ili9341; \
		sudo systemctl stop fbcp-ili9341.service 2>/dev/null || true; \
		sudo systemctl disable fbcp-ili9341.service 2>/dev/null || true; \
		sudo rm -f /etc/systemd/system/fbcp-ili9341.service; \
		sudo systemctl daemon-reload; \
		CONFIG='/boot/firmware/config.txt'; \
		[ ! -f \"\$$CONFIG\" ] && CONFIG='/boot/config.txt'; \
		sudo sed -i '/# RAS Car - TFT Display/d' \"\$$CONFIG\"; \
		sudo sed -i '/dtoverlay=ili9488/d' \"\$$CONFIG\"; \
		sudo sed -i '/dtoverlay=mipi-dbi-spi/d' \"\$$CONFIG\"; \
		sudo sed -i '/^dtparam=width=480,height=320$$/d' \"\$$CONFIG\"; \
		sudo sed -i '/^dtparam=dc-gpio=.*reset-gpio=/d' \"\$$CONFIG\"; \
		sudo sed -i 's/ fbcon=map:1//' /boot/firmware/cmdline.txt 2>/dev/null || true; \
	"
	@echo "✅ Cleaned. Run 'make setup-tft' to re-install."

# ─── Touch (XPT2046) ───────────────────────────────────────────────────────────

setup-touch: ## Setup XPT2046 touch controller on Pi
	@echo "👆 Installing touch driver on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		export TOUCH_CS=$(TOUCH_CS); \
		export TOUCH_IRQ_PIN=$(TOUCH_IRQ_PIN); \
		export TOUCH_SPEED=$(TOUCH_SPEED); \
		bash -s" < scripts/setup-touch.sh
	@echo "✅ Touch setup complete. Reboot Pi: make pi-reboot"

clean-setup-touch: ## Remove touch config from Pi
	@echo "🧹 Cleaning touch config on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		CONFIG='/boot/firmware/config.txt'; \
		[ ! -f \"\$$CONFIG\" ] && CONFIG='/boot/config.txt'; \
		sudo sed -i '/# RAS Car - Touch/d' \"\$$CONFIG\"; \
		sudo sed -i '/dtoverlay=ads7846/d' \"\$$CONFIG\"; \
		sudo rm -f /etc/udev/rules.d/99-touch.rules; \
		sudo rm -f /etc/udev/rules.d/99-touch-cal.rules; \
		sudo udevadm control --reload-rules; \
	"
	@echo "✅ Touch config removed. Reboot to apply: make pi-reboot"

# ─── System ──────────────────────────────────────────────────────────────────

logs: ## Show Pi system logs
	ssh $(PI_USER)@$(PI_HOST) "journalctl -f"

status: ## Check Pi status
	@echo "📡 Pinging $(PI_HOST)..."
	@ping -c 1 $(PI_HOST) > /dev/null 2>&1 \
		&& echo "✅ $(PI_HOST) is reachable" \
		|| echo "❌ $(PI_HOST) is unreachable"
	@echo ""
	@ssh $(PI_USER)@$(PI_HOST) "\
		echo '── System ──'; \
		uname -a; \
		echo ''; \
		echo '── Uptime ──'; \
		uptime; \
		echo ''; \
		echo '── Memory ──'; \
		free -h; \
		echo ''; \
		echo '── Disk ──'; \
		df -h /; \
		echo ''; \
		echo '── Temperature ──'; \
		vcgencmd measure_temp 2>/dev/null || echo 'N/A'; \
	" 2>/dev/null || echo "⚠️  Cannot SSH to $(PI_HOST)"

# ─── Systemd Service ─────────────────────────────────────────────────────────

service-install: ## Install systemd service on Pi (auto-start on boot)
	@echo "📦 Installing ras-car.service on $(PI_HOST)..."
	scp scripts/ras-car.service $(PI_USER)@$(PI_HOST):/tmp/ras-car.service
	scp scripts/flutter-pi-tft.sh $(PI_USER)@$(PI_HOST):/tmp/flutter-pi-tft
	ssh $(PI_USER)@$(PI_HOST) "\
		sudo mv /tmp/flutter-pi-tft /usr/local/bin/flutter-pi-tft && \
		sudo chmod +x /usr/local/bin/flutter-pi-tft && \
		sudo mv /tmp/ras-car.service /etc/systemd/system/ras-car.service && \
		sudo systemctl daemon-reload && \
		sudo systemctl enable ras-car.service && \
		sudo systemctl start ras-car.service \
	"
	@echo "✅ Service installed and started!"
	@echo "   View logs: make service-logs"

service-uninstall: ## Remove systemd service from Pi
	@echo "🗑️  Removing ras-car.service from $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		sudo systemctl stop ras-car.service 2>/dev/null || true && \
		sudo systemctl disable ras-car.service 2>/dev/null || true && \
		sudo rm -f /etc/systemd/system/ras-car.service && \
		sudo systemctl daemon-reload \
	"
	@echo "✅ Service removed"

service-status: ## Check service status on Pi
	ssh $(PI_USER)@$(PI_HOST) "sudo systemctl status ras-car.service"

service-logs: ## Show service logs on Pi
	ssh $(PI_USER)@$(PI_HOST) "sudo journalctl -u ras-car.service -f"

service-restart: ## Restart service on Pi
	ssh $(PI_USER)@$(PI_HOST) "sudo systemctl restart ras-car.service"

# ─── Boot Customization ──────────────────────────────────────────────────────

SPLASH_IMAGE ?= assets/splash.png

boot-splash: ## Install custom boot splash logo on Pi
	@echo "🎨 Installing boot splash on $(PI_HOST)..."
	@test -f $(SPLASH_IMAGE) || { echo "❌ $(SPLASH_IMAGE) not found. Create a PNG splash image first."; exit 1; }
	scp $(SPLASH_IMAGE) $(PI_USER)@$(PI_HOST):/tmp/ras-car-splash.png
	ssh $(PI_USER)@$(PI_HOST) 'bash -s' < scripts/setup-splash.sh
	@echo "💡 Reboot Pi to see: make pi-reboot"

boot-splash-reset: ## Reset boot splash to default Raspberry Pi logo
	@echo "🔄 Resetting boot splash on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		sudo systemctl stop ras-car-splash.service 2>/dev/null || true; \
		sudo systemctl disable ras-car-splash.service 2>/dev/null || true; \
		sudo rm -f /etc/systemd/system/ras-car-splash.service; \
		sudo rm -f /opt/ras-car/splash.png; \
		sudo systemctl daemon-reload; \
		CONFIG='/boot/firmware/config.txt'; \
		[ ! -f \"\$$CONFIG\" ] && CONFIG='/boot/config.txt'; \
		sudo sed -i '/# RAS Car - Silent boot/d; /disable_splash=1/d; /boot_delay=0/d' \"\$$CONFIG\" 2>/dev/null || true \
	"
	@echo "✅ Boot splash reset to default. Reboot to apply: make pi-reboot"

boot-silent: ## Setup silent boot (no console, straight to app)
	@echo "🔇 Configuring silent boot on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) 'bash -s' < scripts/setup-silent-boot.sh
	@echo "💡 Reboot Pi to apply: make pi-reboot"

boot-revert: ## Revert boot to normal console mode
	@echo "🔄 Reverting boot config on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		sudo systemctl unmask getty@tty1.service 2>/dev/null || true; \
		sudo systemctl disable blank-screen.service 2>/dev/null || true; \
		sudo rm -f /etc/systemd/system/blank-screen.service; \
		rm -f ~/.hushlogin; \
		echo '✅ Reverted. Edit cmdline.txt & config.txt manually to remove quiet options.' \
	"

pi-reboot: ## Reboot Raspberry Pi
	@echo "🔁 Rebooting $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "sudo reboot" || true
	@echo "⏳ Pi is rebooting..."

# ─── Desktop GUI ─────────────────────────────────────────────────────────

desktop-enable: ## Enable Pi desktop GUI (taskbar, WiFi, etc.)
	@echo "🖥️  Enabling desktop on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		sudo systemctl stop ras-car.service 2>/dev/null || true; \
		sudo systemctl disable ras-car.service 2>/dev/null || true; \
		sudo systemctl unmask getty@tty1.service 2>/dev/null || true; \
		sudo systemctl set-default graphical.target; \
		if ! dpkg -l | grep -q raspberrypi-ui-mods; then \
			echo '📦 Installing desktop packages (this may take a while)...'; \
			sudo apt-get update -y && \
			sudo apt-get install -y raspberrypi-ui-mods lxpanel lxsession pi-greeter; \
		fi; \
		sudo systemctl enable lightdm 2>/dev/null || true; \
		sudo systemctl start lightdm 2>/dev/null || true; \
		CONFIG='/boot/firmware/cmdline.txt'; \
		[ ! -f \"\$$CONFIG\" ] && CONFIG='/boot/cmdline.txt'; \
		sudo sed -i 's/ quiet//g; s/ loglevel=[0-9]//g; s/ logo.nologo//g; s/ vt.global_cursor_default=[0-9]//g' \"\$$CONFIG\" 2>/dev/null || true; \
		BCONFIG='/boot/firmware/config.txt'; \
		[ ! -f \"\$$BCONFIG\" ] && BCONFIG='/boot/config.txt'; \
		sudo sed -i '/# RAS Car - Silent boot/d; /disable_splash=1/d; /boot_delay=0/d' \"\$$BCONFIG\" 2>/dev/null || true \
	"
	@echo "✅ Desktop enabled. Reboot to apply: make pi-reboot"
	@echo "   (ras-car service disabled to avoid conflicts)"

desktop-disable: ## Disable desktop, switch back to ras-car app
	@echo "🖥️  Disabling desktop on $(PI_HOST)..."
	ssh $(PI_USER)@$(PI_HOST) "\
		sudo systemctl stop lightdm 2>/dev/null || true; \
		sudo systemctl set-default multi-user.target; \
		sudo systemctl enable ras-car.service 2>/dev/null || true \
	"
	@echo "✅ Desktop disabled → CLI + ras-car app."
	@echo "   Reboot to apply: make pi-reboot"
	@echo "   Optionally re-apply silent boot: make boot-silent"

desktop-status: ## Check if Pi desktop GUI is enabled
	@ssh $(PI_USER)@$(PI_HOST) "\
		target=\$$(systemctl get-default); \
		echo \"Boot target: \$$target\"; \
		if [ \"\$$target\" = 'graphical.target' ]; then \
			echo '🖥️  Desktop GUI: ENABLED'; \
		else \
			echo '💻 Desktop GUI: DISABLED (CLI only)'; \
		fi; \
		echo ''; \
		echo \"ras-car.service: \$$(systemctl is-enabled ras-car.service 2>/dev/null || echo 'not installed')\"; \
		echo \"lightdm: \$$(systemctl is-active lightdm 2>/dev/null || echo 'inactive')\" \
	"

# ─── Cleanup ─────────────────────────────────────────────────────────────────

clean: ## Clean build artifacts
	@echo "🧹 Cleaning..."
	rm -rf build/
	docker compose down --remove-orphans 2>/dev/null || true
	@echo "✅ Clean"

clean-all: clean ## Clean everything including Docker volumes
	docker compose down -v 2>/dev/null || true
	docker rmi $(DOCKER_IMAGE) 2>/dev/null || true
	@echo "✅ Full clean"
