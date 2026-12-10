FROM gradle:9.9.3-jdk21
# Shared libraries the headless Android emulator needs. No privileges are added.
RUN apt-get update && apt-get install -y --no-install-recommends \
    libpulse0 libnss3 libxkbfile1 libx11-6 libxcb1 libxcomposite1 libxcursor1 libxdamage1 libxext6 libxfixes3 \
    libxi6 libxrender1 libxtst6 libgl1 libdrm2 libgbm1 libasound2t64 libxkbcommon0 libxcb-cursor0 libdbus-1-3 \
    libfontconfig1 libbsd0 libpng16-16 unzip git \
    && rm -rf /var/lib/apt/lists/*
