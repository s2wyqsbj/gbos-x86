CC ?= gcc
PKG_CFLAGS := $(shell pkg-config --cflags libudev 2>/dev/null)
PKG_LIBS := $(shell pkg-config --libs libudev 2>/dev/null || echo "-ludev") -lm

all: brightness

brightness: dpAux.c brightness.c tables.c main.c
	$(CC) -g -D_GNU_SOURCE $(PKG_CFLAGS) -o $@ $^ $(PKG_LIBS)

clean:
	rm -f brightness
