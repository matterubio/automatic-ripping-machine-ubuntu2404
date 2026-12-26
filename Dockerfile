# --- Stage 1: Build HandBrakeCLI 1.9.2 from source with QSV ---
FROM ubuntu:24.04 AS hb-builder

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    autoconf automake build-essential ca-certificates cmake git libtool libtool-bin m4 meson nasm ninja-build \
    pkg-config python3 tar wget xz-utils yasm \
    libass-dev libbluray-dev libbz2-dev libdrm-dev libdvdnav-dev libdvdread-dev \
    libfontconfig-dev libfreetype6-dev libfribidi-dev libharfbuzz-dev libjansson-dev \
    libturbojpeg0-dev libvpx-dev libx264-dev liblzma-dev libmp3lame-dev libnuma-dev \
    libogg-dev libopus-dev libsamplerate0-dev libspeex-dev libtheora-dev libva-dev \
    libvorbis-dev libvpl-dev libxml2-dev zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch 1.9.2 https://github.com/HandBrake/HandBrake.git /tmp/hb-src \
    && cd /tmp/hb-src \
    && ./configure --launch-jobs=$(nproc) --disable-gtk --enable-qsv --launch \
    && mkdir -p /usr/local/bin \
    && cp /tmp/hb-src/build/HandBrakeCLI /usr/local/bin/HandBrakeCLI \
    && rm -rf /tmp/hb-src

# --- Stage 2: Build minimal FFmpeg 4.4.5 shared libs for makemkvcon ---
FROM ubuntu:24.04 AS ff4-builder

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential ca-certificates curl nasm pkg-config tar xz-utils zlib1g-dev \
    && curl -fsSL https://ffmpeg.org/releases/ffmpeg-4.4.5.tar.xz -o /tmp/ffmpeg.tar.xz --retry 5 --retry-all-errors\
    && tar -xf /tmp/ffmpeg.tar.xz -C /tmp \
    && cd /tmp/ffmpeg-4.4.5 \
    && ./configure --prefix=/opt/ffmpeg4 --enable-shared --disable-static \
       --disable-programs --disable-doc --disable-everything \
       --enable-decoder=ac3,eac3,dts,truehd,mlp,flac,pcm_s16le,pcm_s24le \
       --enable-encoder=ac3,eac3,flac,pcm_s16le,pcm_s24le \
    && make -j"$(nproc)" && make install \
    && rm -rf /tmp/ffmpeg.tar.xz /tmp/ffmpeg-4.4.5

# --- Stage 3: Final ARM runtime image on Ubuntu 24.04 ---
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive \
    ARM_UID=1050 \
    ARM_GID=1050 \
    HOME=/home/arm \
    TZ=America/Indiana/Indianapolis \
    LIBVA_DRIVER_NAME=iHD

RUN apt-get update \
    && echo "libdvd-pkg libdvd-pkg/first-install note" | debconf-set-selections \
    && echo "libdvd-pkg libdvd-pkg/build boolean true" | debconf-set-selections \
    && apt-get install -y --no-install-recommends \
        build-essential \
        debhelper \
        wget \
        ca-certificates curl gnupg udev \
        libva2 libva-drm2 libvpl2 libmfx-gen1.2 vainfo intel-media-va-driver-non-free \
        libass9 libbluray2 libbz2-1.0 libdrm2 libdvdnav4 libdvdread8 libdvd-pkg \
        tesseract-ocr tesseract-ocr-eng \
        libfontconfig1 libfreetype6 libfribidi0 libharfbuzz0b libjansson4 \
        libturbojpeg libvpx9 libx264-164 liblzma5 libmp3lame0 libnuma1 \
        libogg0 libopus0 libspeex1 libtheora0 libvorbis0a libvorbisenc2 \
        libdiscid0 \
        ffmpeg mkvtoolnix lame \
        python3 python3-pip python3-yaml python3-bcrypt python3-requests python3-psutil \
        python3-flask python3-sqlalchemy python3-flask-sqlalchemy python3-flask-migrate \
        python3-flask-cors python3-flask-login python3-pyudev python3-prettytable \
        python3-musicbrainzngs python3-xmltodict eject lsdvd git \
    && dpkg-reconfigure -f noninteractive libdvd-pkg \
    && ldconfig \
    && (ldconfig -p | grep -qi dvdcss || find /usr/lib /lib -name "*dvdcss*" | grep -q .) \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd -f render \
    && (getent group arm >/dev/null || groupadd -g "${ARM_GID}" arm) \
    && (id -u arm >/dev/null 2>&1 || useradd -u "${ARM_UID}" -g "${ARM_GID}" -m -s /bin/bash arm) \
    && usermod -aG root,video,render arm || true

WORKDIR /opt/arm
COPY arm-src/ /opt/arm/
COPY makemkv-bin/makemkvcon /usr/local/bin/makemkvcon
COPY makemkv-lib/ /usr/local/lib/
COPY --from=hb-builder /usr/local/bin/HandBrakeCLI /usr/local/bin/HandBrakeCLI
COPY --from=ff4-builder /opt/ffmpeg4/lib/libavcodec.so.58* /usr/local/lib/
COPY --from=ff4-builder /opt/ffmpeg4/lib/libavutil.so.56* /usr/local/lib/
COPY arm-entrypoint.sh /usr/local/bin/arm-entrypoint.sh

RUN chmod +x /usr/local/bin/makemkvcon /usr/local/bin/HandBrakeCLI /usr/local/bin/arm-entrypoint.sh \
    && ldconfig \
    && mkdir -p /mnt/dev/sr0 /home/arm/.MakeMKV \
    && echo "/dev/sr0  /mnt/dev/sr0  udf,iso9660  user,noauto,exec,utf8  0  0" >> /etc/fstab \
    && python3 -c 'import pathlib; p = pathlib.Path("/opt/arm/arm/ui/__init__.py"); s = p.read_text(); t = "app.config[\x27SQLALCHEMY_DATABASE_URI\x27] = sqlitefile"; r = t + "\napp.config[\x27SQLALCHEMY_ENGINE_OPTIONS\x27] = {\x27connect_args\x27: {\x27check_same_thread\x27: False}}"; p.write_text(s.replace(t, r, 1)) if (t in s and "\x27check_same_thread\x27: False" not in s) else None' \
    && apt-get update && apt-get install -y --no-install-recommends python3-dev \
    && pip3 install --no-cache-dir --break-system-packages apprise netifaces Flask-WTF discid pydvdid \
    && if [ -f /opt/arm/requirements.txt ]; then \
      grep -v 'arm-dependencies/requirements.txt' /opt/arm/requirements.txt \
        | pip3 install --no-cache-dir --break-system-packages -r /dev/stdin; \
    fi \
    && apt-get purge -y --auto-remove python3-dev \
    && chown -R 1050:1050 /home/arm \
    && rm -rf /var/lib/apt/lists/*

EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/arm-entrypoint.sh"]
