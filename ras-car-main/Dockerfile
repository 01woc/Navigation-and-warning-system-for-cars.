# =============================================================================
# RAS Car - Flutter Pi Build Environment
# Multi-stage Docker build for cross-compiling Flutter app to aarch64
# =============================================================================

FROM ubuntu:22.04 AS builder

ENV DEBIAN_FRONTEND=noninteractive

# Install dependencies
RUN apt-get update && apt-get install -y \
    curl \
    git \
    unzip \
    xz-utils \
    zip \
    clang \
    cmake \
    ninja-build \
    pkg-config \
    libgtk-3-dev \
    liblzma-dev \
    libstdc++-12-dev \
    && rm -rf /var/lib/apt/lists/*

# Install Flutter SDK
ARG FLUTTER_VERSION=3.24.0
ENV FLUTTER_HOME=/opt/flutter
ENV PATH="${FLUTTER_HOME}/bin:${FLUTTER_HOME}/bin/cache/dart-sdk/bin:${PATH}"

RUN git clone --depth 1 --branch ${FLUTTER_VERSION} \
    https://github.com/flutter/flutter.git ${FLUTTER_HOME} \
    && flutter precache \
    && flutter config --no-analytics \
    && dart --disable-analytics

# Activate flutterpi_tool
RUN dart pub global activate flutterpi_tool
ENV PATH="${PATH}:/root/.pub-cache/bin"

# Set working directory
WORKDIR /app

# Copy pubspec first for dependency caching
COPY pubspec.yaml pubspec.lock* ./

# Get dependencies
RUN flutter pub get

# Copy rest of the source code
COPY . .

# Default: build release for aarch64 (Raspberry Pi 4/5)
CMD ["bash", "-c", "flutterpi_tool build --arch=arm64 --release && echo '✅ Build complete!'"]
