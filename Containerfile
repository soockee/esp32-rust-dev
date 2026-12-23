# Rust for the ESP32: compiler, ESP-IDF build dependencies and flashing tools. Used by esp32.ps1.
FROM docker.io/espressif/idf-rust:esp32_1.95.0.0@sha256:1f90203f191cc94d7da1acf4da0e0e87aac128165115c1512f30668359f09dc6

USER root
ARG ESPTOOL_VERSION=5.3.1
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bison ca-certificates cmake curl flex gcc git gperf libc6-dev libffi-dev libssl-dev libudev-dev \
      libusb-1.0-0 ninja-build pkg-config python3 python3-pip python3-venv socat unzip wget xz-utils \
 && rm -rf /var/lib/apt/lists/* \
 && python3 -m venv /opt/esptool \
 && /opt/esptool/bin/pip install --no-cache-dir --disable-pip-version-check "esptool==${ESPTOOL_VERSION}" \
 && install -d -o esp -g esp /cache /project
# For VS Code. Newer versions need a newer cargo than the base image has: update both together.
ARG RUST_ANALYZER_VERSION=2026-04-13
ARG RUST_ANALYZER_SHA256=9faaf99da0b22d3416e040e423b0591a6fa98f63e3b3f9f9f0984be89165e747
RUN curl -fsSL "https://github.com/rust-lang/rust-analyzer/releases/download/${RUST_ANALYZER_VERSION}/rust-analyzer-x86_64-unknown-linux-gnu.gz" \
      | gunzip > /usr/local/bin/rust-analyzer \
 && echo "${RUST_ANALYZER_SHA256}  /usr/local/bin/rust-analyzer" | sha256sum -c \
 && chmod 755 /usr/local/bin/rust-analyzer
COPY --chmod=755 bin/ /usr/local/bin/

# Everything downloaded or built goes to the volume on /cache. "cargo run" flashes the board.
ENV CARGO_HOME=/cache/cargo \
    ESP_IDF_TOOLS_INSTALL_DIR=custom:/cache/espressif \
    CARGO_TARGET_XTENSA_ESP32_ESPIDF_RUNNER=esp32-flash

USER esp
WORKDIR /project
ENTRYPOINT ["bash", "-c", "source ~/export-esp.sh && exec \"$@\"", "bash"]
CMD ["bash"]
