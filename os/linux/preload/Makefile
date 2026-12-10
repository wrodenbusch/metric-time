# libemt_preload.so - the LD_PRELOAD shim.  Linux/glibc only.
CC      ?= cc
CXX     ?= c++
PREFIX  ?= /usr/local
LIBDIR  ?= $(PREFIX)/lib
B        = build
LIBEMT   = ../../../libs/c
STRICT   = -std=c99 -Wall -Wextra -Werror -pedantic
SRC      = emt_preload.c $(LIBEMT)/src/emt.c $(LIBEMT)/src/emt_adapters.c

all: $(B)/libemt_preload.so

# -fvisibility=hidden: only the interposed libc names are exported; libemt's own
# symbols stay private so the shim cannot clash with a program that uses libemt.
$(B)/libemt_preload.so: $(SRC)
	mkdir -p $(B)
	$(CC) $(STRICT) -O2 -g -fPIC -fvisibility=hidden -shared -I$(LIBEMT)/include $(SRC) -ldl -o $@

$(B)/test_core: tests/test_core.c $(SRC)
	mkdir -p $(B)
	$(CC) $(STRICT) -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all -DEMT_PRELOAD_TEST \
	    -I$(LIBEMT)/include tests/test_core.c $(SRC) -o $@

$(B)/probe: tests/probe.c
	mkdir -p $(B)
	$(CC) -std=c99 -Wall -Wextra -Werror -O2 tests/probe.c -o $@

$(B)/probe_cxx: tests/probe_cxx.cc
	mkdir -p $(B)
	-$(CXX) -O2 tests/probe_cxx.cc -o $@

test: $(B)/libemt_preload.so $(B)/test_core $(B)/probe $(B)/probe_cxx
	$(MAKE) -C ../../cli build/emt
	tests/run-tests.sh

install: $(B)/libemt_preload.so
	install -d $(DESTDIR)$(LIBDIR)
	install -m 755 $(B)/libemt_preload.so $(DESTDIR)$(LIBDIR)/libemt_preload.so

uninstall:
	rm -f $(DESTDIR)$(LIBDIR)/libemt_preload.so

clean:
	rm -rf $(B)

.PHONY: all test install uninstall clean
