# Test image for libs/spreadsheets: LibreOffice Calc with its Python-UNO bridge, plus a virtual
# X display and xdotool so that the "what happens when a stamp is typed" experiment uses the real
# keyboard input path. Built and used only by test/run.sh; nothing is installed on the host.
FROM debian:trixie-slim
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      libreoffice-calc libreoffice-gtk3 python3 python3-uno xvfb xdotool xauth fonts-dejavu-core \
 && rm -rf /var/lib/apt/lists/*
