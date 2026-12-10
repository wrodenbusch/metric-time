# emt - the Earth Metric Time command-line tool (Linux, macOS, any POSIX system).
#
#   make            build/emt
#   make test       run tests/run-tests.sh against build/emt
#   make install    PREFIX=/usr/local DESTDIR=   (binary, man page, completions)
#
# The tool compiles libemt's two source files straight in, so the binary has no
# runtime dependency on a shared libemt.

CC       ?= cc
PREFIX   ?= /usr/local
BINDIR   ?= $(PREFIX)/bin
MANDIR   ?= $(PREFIX)/share/man
DATADIR  ?= $(PREFIX)/share
B         = build
LIBEMT    = ../../libs/c

STRICT    = -std=c99 -Wall -Wextra -Werror -pedantic
CFLAGS   ?= -O2 -g
SRC       = src/main.c src/when.c src/cal.c src/sched.c src/misc.c \
            $(LIBEMT)/src/emt.c $(LIBEMT)/src/emt_adapters.c
HDR       = src/emtcli.h $(LIBEMT)/include/emt.h $(LIBEMT)/include/emt_adapters.h

all: $(B)/emt

$(B)/emt: $(SRC) $(HDR)
	mkdir -p $(B)
	$(CC) $(STRICT) $(CFLAGS) $(CPPFLAGS) -I$(LIBEMT)/include $(SRC) $(LDFLAGS) -o $@

$(B)/emt-san: $(SRC) $(HDR)
	mkdir -p $(B)
	$(CC) $(STRICT) -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all -I$(LIBEMT)/include $(SRC) -o $@

test: $(B)/emt $(B)/emt-san
	EMT=$(B)/emt tests/run-tests.sh
	EMT=$(B)/emt-san EMT_SKIP_SLOW=1 tests/run-tests.sh

install: $(B)/emt
	install -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(MANDIR)/man1 \
	    $(DESTDIR)$(DATADIR)/bash-completion/completions \
	    $(DESTDIR)$(DATADIR)/zsh/site-functions \
	    $(DESTDIR)$(DATADIR)/fish/vendor_completions.d
	install -m 755 $(B)/emt $(DESTDIR)$(BINDIR)/emt
	install -m 644 man/emt.1 $(DESTDIR)$(MANDIR)/man1/emt.1
	install -m 644 completions/emt.bash $(DESTDIR)$(DATADIR)/bash-completion/completions/emt
	install -m 644 completions/_emt $(DESTDIR)$(DATADIR)/zsh/site-functions/_emt
	install -m 644 completions/emt.fish $(DESTDIR)$(DATADIR)/fish/vendor_completions.d/emt.fish

uninstall:
	rm -f $(DESTDIR)$(BINDIR)/emt $(DESTDIR)$(MANDIR)/man1/emt.1
	rm -f $(DESTDIR)$(DATADIR)/bash-completion/completions/emt
	rm -f $(DESTDIR)$(DATADIR)/zsh/site-functions/_emt
	rm -f $(DESTDIR)$(DATADIR)/fish/vendor_completions.d/emt.fish

clean:
	rm -rf $(B)

.PHONY: all test install uninstall clean
