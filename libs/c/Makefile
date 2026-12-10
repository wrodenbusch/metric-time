# SPDX-License-Identifier: MIT OR Apache-2.0
# libemt - Earth Metric Time for C.  Plain Makefile (a CMakeLists.txt is provided too).
#
#   make            static + shared library and emt.pc, in build/
#   make check      everything below, plus a check that the version agrees everywhere
#   make test       full vectors + API tests, strict C99 flags
#   make test-asan  the same under AddressSanitizer + UndefinedBehaviorSanitizer
#   make fuzz       deterministic fuzz (parsers; formatters, templates, words) under the sanitizers
#   make install    PREFIX=/usr/local DESTDIR=

VERSION   = 0.1.0
# 0.x: every minor release may break the ABI, so the SONAME carries major.minor.
SOVERSION = 0.1
AR       ?= ar
PYTHON   ?= python3
PREFIX   ?= /usr/local
LIBDIR   ?= $(PREFIX)/lib
INCLUDEDIR ?= $(PREFIX)/include
DATADIR  ?= $(PREFIX)/share
B         = build

# The library itself is built without -Werror, so a newer compiler's new warning cannot
# break a distribution build.  The tests (make test/check, and CI) add -Werror.
WARN      = -std=c99 -Wall -Wextra -pedantic
WERROR   ?= -Werror
STRICT    = $(WARN) $(WERROR)
CFLAGS   ?= -O2 -g
SAN       = -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer

REPO      = ../..
VECTORS  ?= $(REPO)/vectors/vectors.json
REFDIR   ?= $(REPO)/reference
FUZZ_DIFF ?= 50000
FUZZ_ITERS ?= 3000000

SRC       = src/emt.c src/emt_adapters.c
HDR       = include/emt.h include/emt_adapters.h

UNAME_S := $(shell uname -s)
ifeq ($(UNAME_S),Darwin)
SHLIB     = libemt.$(SOVERSION).dylib
SHLINK    = libemt.dylib
SHFLAGS   = -dynamiclib -install_name $(LIBDIR)/$(SHLIB) -current_version $(VERSION) -compatibility_version $(SOVERSION)
else
SHLIB     = libemt.so.$(VERSION)
SHSONAME  = libemt.so.$(SOVERSION)
SHLINK    = libemt.so
SHFLAGS   = -shared -Wl,-soname,$(SHSONAME)
endif

all: $(B)/libemt.a $(B)/$(SHLIB) $(B)/emt.pc

$(B):
	mkdir -p $(B)

$(B)/emt.o: src/emt.c $(HDR) | $(B)
	$(CC) $(WARN) $(CFLAGS) $(CPPFLAGS) -fPIC -Iinclude -c src/emt.c -o $@

$(B)/emt_adapters.o: src/emt_adapters.c $(HDR) | $(B)
	$(CC) $(WARN) $(CFLAGS) $(CPPFLAGS) -fPIC -Iinclude -c src/emt_adapters.c -o $@

$(B)/libemt.a: $(B)/emt.o $(B)/emt_adapters.o
	rm -f $@
	$(AR) rcs $@ $^

$(B)/$(SHLIB): $(B)/emt.o $(B)/emt_adapters.o
	$(CC) $(SHFLAGS) $(LDFLAGS) -o $@ $^
ifneq ($(UNAME_S),Darwin)
	ln -sf $(SHLIB) $(B)/$(SHSONAME)
endif
	ln -sf $(SHLIB) $(B)/$(SHLINK)

# libdir and includedir are written relative to ${prefix} when they are under PREFIX,
# so an installed tree can be moved.
PC_LIBDIR     = $(patsubst $(PREFIX)/%,$${prefix}/%,$(LIBDIR))
PC_INCLUDEDIR = $(patsubst $(PREFIX)/%,$${prefix}/%,$(INCLUDEDIR))
$(B)/emt.pc: emt.pc.in | $(B)
	sed -e 's|@PREFIX@|$(PREFIX)|g' -e 's|@LIBDIR@|$(PC_LIBDIR)|g' \
	    -e 's|@INCLUDEDIR@|$(PC_INCLUDEDIR)|g' -e 's|@VERSION@|$(VERSION)|g' emt.pc.in > $@

# The flattened vectors are a build artefact, regenerated from the JSON every time.
$(B)/vectors.txt: $(VECTORS) tests/vectors_to_txt.py $(REFDIR)/emt_ref.py | $(B)
	$(PYTHON) tests/vectors_to_txt.py $(VECTORS) $(REFDIR) $@ $(FUZZ_DIFF)

$(B)/test_vectors: tests/test_vectors.c $(SRC) $(HDR) | $(B)
	$(CC) $(STRICT) -O2 -g -Iinclude tests/test_vectors.c $(SRC) -o $@

$(B)/test_api: tests/test_api.c $(SRC) $(HDR) | $(B)
	$(CC) $(STRICT) -O2 -g -Iinclude tests/test_api.c $(SRC) -o $@

$(B)/test_vectors_san: tests/test_vectors.c $(SRC) $(HDR) | $(B)
	$(CC) $(STRICT) -O1 -g $(SAN) -Iinclude tests/test_vectors.c $(SRC) -o $@

$(B)/test_api_san: tests/test_api.c $(SRC) $(HDR) | $(B)
	$(CC) $(STRICT) -O1 -g $(SAN) -Iinclude tests/test_api.c $(SRC) -o $@

$(B)/fuzz_parse: tests/fuzz_parse.c src/emt.c $(HDR) | $(B)
	$(CC) $(STRICT) -O1 -g $(SAN) -Iinclude tests/fuzz_parse.c src/emt.c -o $@

# also a libFuzzer target: clang -fsanitize=fuzzer,address,undefined -DEMT_LIBFUZZER ...
$(B)/fuzz_target: tests/fuzz_target.c src/emt.c $(HDR) | $(B)
	$(CC) $(STRICT) -O1 -g $(SAN) -Iinclude tests/fuzz_target.c src/emt.c -o $@

# links the shared library the way a user would, through pkg-config-style flags
$(B)/test_shared: tests/test_api.c $(B)/$(SHLIB) | $(B)
	$(CC) $(STRICT) -O2 -Iinclude tests/test_api.c -L$(B) -lemt -o $@
ifeq ($(UNAME_S),Darwin)
	@# The dylib's install name is its final path, and macOS strips DYLD_LIBRARY_PATH from
	@# anything started through /bin/sh, so point the test binary at the build directory.
	install_name_tool -change $(LIBDIR)/$(SHLIB) @loader_path/$(SHLIB) $@
endif

test: $(B)/test_vectors $(B)/test_api $(B)/test_shared $(B)/vectors.txt
	$(B)/test_vectors $(B)/vectors.txt
	$(B)/test_api
	LD_LIBRARY_PATH=$(B) DYLD_LIBRARY_PATH=$(B) $(B)/test_shared

test-asan: $(B)/test_vectors_san $(B)/test_api_san $(B)/vectors.txt
	$(B)/test_vectors_san $(B)/vectors.txt
	$(B)/test_api_san

fuzz: $(B)/fuzz_parse $(B)/fuzz_target
	$(B)/fuzz_parse $(FUZZ_ITERS)
	$(B)/fuzz_target $(FUZZ_ITERS)

# The version is written in three places; they must agree, and SOVERSION is its major.minor.
check-version:
	@h=$$(sed -n 's/^#define EMT_VERSION_STRING "\(.*\)"/\1/p' include/emt.h); \
	c=$$(sed -n 's/^project(emt VERSION \([0-9.]*\).*/\1/p' CMakeLists.txt); \
	n=$$(sed -n -e 's/^#define EMT_VERSION_MAJOR //p' -e 's/^#define EMT_VERSION_MINOR //p' -e 's/^#define EMT_VERSION_PATCH //p' include/emt.h | paste -sd. -); \
	echo "version: Makefile $(VERSION), emt.h $$h ($$n), CMakeLists.txt $$c, SOVERSION $(SOVERSION)"; \
	test "$$h" = "$(VERSION)" && test "$$c" = "$(VERSION)" && test "$$n" = "$(VERSION)" && \
	case "$(VERSION)" in $(SOVERSION).*) true;; *) echo "SOVERSION is not major.minor of VERSION"; false;; esac

check: all check-version test test-asan fuzz

install: all
	install -d $(DESTDIR)$(LIBDIR)/pkgconfig $(DESTDIR)$(INCLUDEDIR)
	install -m 644 $(HDR) $(DESTDIR)$(INCLUDEDIR)/
	install -m 644 $(B)/libemt.a $(DESTDIR)$(LIBDIR)/
	install -m 755 $(B)/$(SHLIB) $(DESTDIR)$(LIBDIR)/
ifneq ($(UNAME_S),Darwin)
	ln -sf $(SHLIB) $(DESTDIR)$(LIBDIR)/$(SHSONAME)
else
	# the install name is baked in at link time from the PREFIX of that build; set it to where
	# the library is being installed now (found on a real Mac: make check, then make install
	# PREFIX=elsewhere, gave a dylib that programs looked for in /usr/local/lib)
	install_name_tool -id $(LIBDIR)/$(SHLIB) $(DESTDIR)$(LIBDIR)/$(SHLIB)
endif
	ln -sf $(SHLIB) $(DESTDIR)$(LIBDIR)/$(SHLINK)
	install -m 644 $(B)/emt.pc $(DESTDIR)$(LIBDIR)/pkgconfig/
	install -d $(DESTDIR)$(DATADIR)/licenses/emt
	install -m 644 LICENSE-MIT LICENSE-APACHE $(DESTDIR)$(DATADIR)/licenses/emt/

uninstall:
	rm -f $(DESTDIR)$(INCLUDEDIR)/emt.h $(DESTDIR)$(INCLUDEDIR)/emt_adapters.h
	rm -f $(DESTDIR)$(LIBDIR)/libemt.a $(DESTDIR)$(LIBDIR)/libemt.so* $(DESTDIR)$(LIBDIR)/libemt*.dylib
	rm -f $(DESTDIR)$(LIBDIR)/pkgconfig/emt.pc
	rm -f $(DESTDIR)$(DATADIR)/licenses/emt/LICENSE-MIT $(DESTDIR)$(DATADIR)/licenses/emt/LICENSE-APACHE
	-rmdir $(DESTDIR)$(DATADIR)/licenses/emt

clean:
	rm -rf $(B)

# emt.pc is always regenerated: it records PREFIX, which may differ between make and make install
.PHONY: all test test-asan fuzz check check-version install uninstall clean $(B)/emt.pc
