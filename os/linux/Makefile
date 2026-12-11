# Earth Metric Time on Linux: everything in one place.
#
#   make             build the emt tool and the LD_PRELOAD shim
#   make test        every test that can run on this machine (no privileges needed)
#   make install     PREFIX=/usr/local DESTDIR=
#   make uninstall
#   make deb         build/emt_<version>_<arch>.deb  (needs dpkg-deb and fakeroot)
#   make deb-test    install-test the .deb, zsh and fish pieces in an ubuntu:24.04 container
#
# Nothing here ever changes the system clock.

VERSION  = 0.1.0
PREFIX  ?= /usr/local
BINDIR  ?= $(PREFIX)/bin
LIBDIR  ?= $(PREFIX)/lib
DATADIR ?= $(PREFIX)/share
ZSH_COMPDIR ?= $(DATADIR)/zsh/site-functions
EMTDATA  = $(DATADIR)/emt
GNOME_UUID = emt-clock@earthmetrictime.org
GNOME_DIR  = $(DATADIR)/gnome-shell/extensions/$(GNOME_UUID)
PLASMA_ID  = org.earthmetrictime.clock
PLASMA_DIR = $(DATADIR)/plasma/plasmoids/$(PLASMA_ID)
VECTORS  = ../../vectors/vectors.json
B        = build

all:
	$(MAKE) -C ../cli
	$(MAKE) -C preload

test: all
	$(MAKE) -C ../../libs/c check
	$(MAKE) -C ../cli test
	$(MAKE) -C preload test
	tests/run-tests.sh

install: all
	$(MAKE) -C ../cli install PREFIX=$(PREFIX) DESTDIR=$(DESTDIR)
	@# the zsh completion directory differs between distributions
	if [ "$(ZSH_COMPDIR)" != "$(DATADIR)/zsh/site-functions" ]; then \
	    install -d $(DESTDIR)$(ZSH_COMPDIR) && \
	    mv $(DESTDIR)$(DATADIR)/zsh/site-functions/_emt $(DESTDIR)$(ZSH_COMPDIR)/_emt && \
	    rmdir -p --ignore-fail-on-non-empty $(DESTDIR)$(DATADIR)/zsh/site-functions; fi
	$(MAKE) -C preload install PREFIX=$(PREFIX) LIBDIR=$(LIBDIR) DESTDIR=$(DESTDIR)
	install -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(EMTDATA)/shell $(DESTDIR)$(EMTDATA)/statusbar $(DESTDIR)$(EMTDATA)/systemd
	install -m 755 statusbar/emt-bar $(DESTDIR)$(BINDIR)/emt-bar
	install -m 644 shell/emt.bash shell/emt.zsh shell/emt.fish $(DESTDIR)$(EMTDATA)/shell/
	install -m 644 statusbar/waybar.jsonc statusbar/polybar.ini statusbar/i3blocks.conf statusbar/i3status.md statusbar/tmux.conf $(DESTDIR)$(EMTDATA)/statusbar/
	install -m 644 systemd/*.timer systemd/*.service systemd/README.md $(DESTDIR)$(EMTDATA)/systemd/
	install -d $(DESTDIR)$(GNOME_DIR)/schemas
	install -m 644 desktop/gnome-shell/$(GNOME_UUID)/metadata.json desktop/gnome-shell/$(GNOME_UUID)/*.js \
	    desktop/gnome-shell/$(GNOME_UUID)/stylesheet.css $(DESTDIR)$(GNOME_DIR)/
	install -m 644 desktop/gnome-shell/$(GNOME_UUID)/schemas/*.xml $(DESTDIR)$(GNOME_DIR)/schemas/
	-glib-compile-schemas $(DESTDIR)$(GNOME_DIR)/schemas
	install -d $(DESTDIR)$(PLASMA_DIR)/contents/ui $(DESTDIR)$(PLASMA_DIR)/contents/code $(DESTDIR)$(PLASMA_DIR)/contents/config
	install -m 644 desktop/plasma/$(PLASMA_ID)/metadata.json $(DESTDIR)$(PLASMA_DIR)/
	install -m 644 desktop/plasma/$(PLASMA_ID)/contents/ui/*.qml $(DESTDIR)$(PLASMA_DIR)/contents/ui/
	install -m 644 desktop/plasma/$(PLASMA_ID)/contents/code/*.js $(DESTDIR)$(PLASMA_DIR)/contents/code/
	install -m 644 desktop/plasma/$(PLASMA_ID)/contents/config/* $(DESTDIR)$(PLASMA_DIR)/contents/config/

uninstall:
	$(MAKE) -C ../cli uninstall PREFIX=$(PREFIX) DESTDIR=$(DESTDIR)
	$(MAKE) -C preload uninstall PREFIX=$(PREFIX) LIBDIR=$(LIBDIR) DESTDIR=$(DESTDIR)
	rm -f $(DESTDIR)$(ZSH_COMPDIR)/_emt $(DESTDIR)$(BINDIR)/emt-bar
	rm -rf $(DESTDIR)$(EMTDATA) $(DESTDIR)$(GNOME_DIR) $(DESTDIR)$(PLASMA_DIR)

# A binary .deb straight from `make install`.  Not a policy-compliant Debian source package:
# no changelog and no lintian run; it does carry usr/share/doc/emt/copyright (MIT OR Apache-2.0).
DEB_ARCH ?= $(shell dpkg --print-architecture 2>/dev/null)
DEB       = $(B)/emt_$(VERSION)_$(DEB_ARCH).deb
deb: all
	rm -rf $(B)/deb-root
	$(MAKE) install PREFIX=/usr ZSH_COMPDIR=/usr/share/zsh/vendor-completions DESTDIR=$(CURDIR)/$(B)/deb-root
	install -d $(B)/deb-root/DEBIAN $(B)/deb-root/usr/share/doc/emt
	{ printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: emt\nSource: https://github.com/wrodenbusch/metric-time\n\nFiles: *\nCopyright: Earth Metric Time contributors\nLicense: MIT or Apache-2.0\n\nLicense: MIT\n'; sed 's/^$$/./; s/^/ /' LICENSE-MIT; printf '\nLicense: Apache-2.0\n On Debian systems the full text is in /usr/share/common-licenses/Apache-2.0.\n'; } > $(B)/deb-root/usr/share/doc/emt/copyright
	chmod 644 $(B)/deb-root/usr/share/doc/emt/copyright
	sed -e 's/@VERSION@/$(VERSION)/' -e 's/@ARCH@/$(DEB_ARCH)/' \
	    -e "s/@SIZE@/$$(du -sk $(B)/deb-root/usr | cut -f1)/" packaging/control.in > $(B)/deb-root/DEBIAN/control
	fakeroot dpkg-deb --build $(B)/deb-root $(DEB)
	dpkg-deb --info $(DEB) | sed -n '1,20p'

deb-test: deb
	docker run --rm -v "$(CURDIR)/../..":/repo:ro -e DEB=/repo/os/linux/$(DEB) ubuntu:24.04 \
	    sh /repo/os/linux/packaging/test-in-container.sh

clean:
	$(MAKE) -C ../cli clean
	$(MAKE) -C preload clean
	rm -rf $(B)

# Cross-compile the arm64 .deb in a container (gcc-aarch64-linux-gnu).  The result is
# inspected (ELF machine, package metadata) but cannot be RUN here: no arm64 emulation.
deb-arm64:
	mkdir -p $(B)
	docker run --rm -v "$(CURDIR)/../..":/repo:ro -v "$(CURDIR)/$(B)":/out -e OWNER="$$(id -u):$$(id -g)" \
	    ubuntu:24.04 sh /repo/os/linux/packaging/cross-arm64-in-container.sh

# Run crontab lines generated by `emt cron` under real cron daemons, inside containers
# (Debian/Ubuntu cron in UTC and in another zone, then cronie in another zone).  The host's
# crontab is never touched.  About 9 minutes.
CRON_RUN = docker run --rm -v "$(CURDIR)/../..":/repo:ro -e DEB=/repo/os/linux/$(DEB)
cron-test: deb
	$(CRON_RUN) -e CRON=cron -e ZONE=UTC ubuntu:24.04 sh /repo/os/linux/packaging/cron-in-container.sh
	$(CRON_RUN) -e CRON=cron -e ZONE=Asia/Kolkata -e EXPECT_TZ=ignored ubuntu:24.04 sh /repo/os/linux/packaging/cron-in-container.sh
	$(CRON_RUN) -e CRON=cronie -e ZONE=Asia/Kolkata -e EXPECT_TZ=honoured ubuntu:24.04 sh /repo/os/linux/packaging/cron-in-container.sh

.PHONY: all test install uninstall deb deb-test deb-arm64 cron-test clean
