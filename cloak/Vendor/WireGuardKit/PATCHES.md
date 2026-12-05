# Vendored WireGuardKit

Copy of `Package.swift` and `Sources/` from [wireguard-apple](https://git.zx2c4.com/wireguard-apple)
tag `1.0.15-26` (licenses: MIT for the Swift/C code, see `COPYING`; GPL-2.0 for the Makefile).

Local patches, needed to build with Xcode 26+/27 and Go 1.23+:

1. `Sources/WireGuardKitC/WireGuardKitC.h`: `#include <sys/types.h>` so `u_int32_t`/`u_char`
   are visible when the module is built with explicit Clang modules.
2. `Sources/WireGuardKitGo/go.mod`, `go.sum`: bumped `golang.org/x/{sys,net,crypto}`. The 2021
   versions use `//go:linkname` references (e.g. `syscall.recvmsg`) that the Go 1.23+ linker rejects.
