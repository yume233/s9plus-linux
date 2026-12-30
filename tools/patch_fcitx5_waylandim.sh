#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Build a patched fcitx5 5.1.7 libwaylandim.so inside the ARM64 rootfs chroot so
# WaylandIMInputContextV2 calls getInputMethod() before createVirtualKeyboard(),
# matching Denial's input-method virtual keyboard restriction without weakening
# automation.protocols.
set -eu

PURGE_DEPS="dpkg-dev cmake ninja-build g++ pkg-config extra-cmake-modules gettext \
libfcitx5core-dev libfcitx5config-dev libfcitx5utils-dev libwayland-dev \
wayland-protocols libxkbcommon-dev libexpat1-dev libfmt-dev libjson-c-dev \
libsystemd-dev libdbus-1-dev libgdk-pixbuf-2.0-dev libcairo2-dev \
libpango1.0-dev"
KEEP_DEPS="iso-codes xkb-data"

cat > /etc/apt/sources.list.d/ubuntu-src.sources <<'EOF'
Types: deb-src
URIs: https://ports.ubuntu.com/ubuntu-ports
Suites: noble noble-updates noble-security
Components: main universe
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF

cleanup() {
    rm -rf /tmp/fcitx5-build /etc/apt/sources.list.d/ubuntu-src.sources
}
trap cleanup EXIT

apt-get -o Acquire::Languages=none -o Acquire::Retries=3 update --error-on=any
# shellcheck disable=SC2086
apt-get -y --no-install-recommends -o Acquire::Retries=3 install $PURGE_DEPS $KEEP_DEPS

rm -rf /tmp/fcitx5-build
mkdir -p /tmp/fcitx5-build
cd /tmp/fcitx5-build
apt-get source fcitx5
src_dir=$(find /tmp/fcitx5-build -maxdepth 1 -mindepth 1 -type d -name 'fcitx5-*' | head -n 1)
test -d "$src_dir"
cd "$src_dir"

python3 - <<'PY'
import pathlib

h = pathlib.Path("src/frontend/waylandim/waylandimserverv2.h")
ht = h.read_text()
old_h = """    WaylandIMInputContextV2(InputContextManager &inputContextManager,
                            WaylandIMServerV2 *server,
                            std::shared_ptr<wayland::WlSeat> seat,
                            wayland::ZwpVirtualKeyboardV1 *vk);"""
new_h = """    WaylandIMInputContextV2(InputContextManager &inputContextManager,
                            WaylandIMServerV2 *server,
                            std::shared_ptr<wayland::WlSeat> seat);"""
assert old_h in ht, "waylandimserverv2.h signature not found"
ht = ht.replace(old_h, new_h, 1)

getter_anchor = "auto *inputMethodManagerV2() { return inputMethodManagerV2_.get(); }"
getter_add = getter_anchor + "\n    auto *virtualKeyboardManagerV1() { return virtualKeyboardManagerV1_.get(); }"
assert getter_anchor in ht, "inputMethodManagerV2 getter not found"
if "virtualKeyboardManagerV1()" not in ht:
    ht = ht.replace(getter_anchor, getter_add, 1)
h.write_text(ht)

c = pathlib.Path("src/frontend/waylandim/waylandimserverv2.cpp")
ct = c.read_text()
old_call = """        auto *ic = new WaylandIMInputContextV2(
            inputContextManager(), this, seat,
            virtualKeyboardManagerV1_->createVirtualKeyboard(seat.get()));"""
new_call = """        auto *ic = new WaylandIMInputContextV2(
            inputContextManager(), this, seat);"""
assert old_call in ct, "waylandimserverv2.cpp call site not found"
ct = ct.replace(old_call, new_call, 1)

old_ctor = """WaylandIMInputContextV2::WaylandIMInputContextV2(
    InputContextManager &inputContextManager, WaylandIMServerV2 *server,
    std::shared_ptr<wayland::WlSeat> seat, wayland::ZwpVirtualKeyboardV1 *vk)
    : VirtualInputContextGlue(inputContextManager), server_(server),
      seat_(std::move(seat)),
      ic_(server->inputMethodManagerV2()->getInputMethod(seat_.get())),
      vk_(vk) {"""
new_ctor = """WaylandIMInputContextV2::WaylandIMInputContextV2(
    InputContextManager &inputContextManager, WaylandIMServerV2 *server,
    std::shared_ptr<wayland::WlSeat> seat)
    : VirtualInputContextGlue(inputContextManager), server_(server),
      seat_(std::move(seat)),
      ic_(server->inputMethodManagerV2()->getInputMethod(seat_.get())),
      vk_(server->virtualKeyboardManagerV1()->createVirtualKeyboard(seat_.get())) {"""
assert old_ctor in ct, "waylandimserverv2.cpp constructor not found"
ct = ct.replace(old_ctor, new_ctor, 1)
c.write_text(ct)
print("FCITX5_WAYLANDIM_PATCHED")
PY

cmake -B build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_INSTALL_LIBDIR=lib/aarch64-linux-gnu \
    -DENABLE_TEST=OFF \
    -DENABLE_DOC=OFF \
    -DENABLE_X11=OFF \
    -DENABLE_ENCHANT=OFF \
    -DENABLE_EMOJI=OFF \
    -DENABLE_LIBUUID=OFF \
    -DENABLE_KEYBOARD=ON \
    -DENABLE_SERVER=ON \
    -DENABLE_WAYLAND=ON
ninja -C build waylandim

target=/usr/lib/aarch64-linux-gnu/fcitx5/libwaylandim.so
cp -a "$target" "${target}.orig-5.1.7"
install -m 644 build/src/frontend/waylandim/libwaylandim.so "$target"
if ldd "$target" | grep -q 'not found'; then
    echo "Missing shared library for patched libwaylandim.so" >&2
    exit 1
fi
apt-mark hold fcitx5-modules

cd /
# shellcheck disable=SC2086
apt-get -y purge $PURGE_DEPS
apt-get -y autoremove --purge
rm -f /etc/apt/sources.list.d/ubuntu-src.sources
apt-get -o Acquire::Languages=none -o Acquire::Retries=3 update --error-on=any
