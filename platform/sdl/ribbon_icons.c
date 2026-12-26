/* SPDX-License-Identifier: GPL-3.0-or-later
 * The touch ribbon's icons (the player's artwork in artworks/ribbon-icons, 128x128 RGBA PNGs with
 * transparent backgrounds), built into the host from that folder (--embed-dir, CMakeLists.txt), in
 * the toggles' order in host.cpp (FIRE, MOVE, ADD, A-MOVE, GUARD, KEYS, ESC, STOP, SCATTER, GRID, BASE, PC).
 * C23 #embed, as launcher_fonts.c. Decoded once by host.cpp (stb_image) into SDL textures. The grid
 * icon (lane A5) is drawn to the same palette: gold tiles with the dark outline. The crate icon
 * (lane A6) is the Money-bar crate button's (host.cpp), embedded here with the ribbon's icons. */
#if defined(__clang__)
#pragma clang diagnostic ignored "-Wc23-extensions"
#endif

const unsigned char ra2_ribbon_icon_fire[] = {
#embed "fire.png"
};
const unsigned char ra2_ribbon_icon_move[] = {
#embed "move.png"
};
const unsigned char ra2_ribbon_icon_add[] = {
#embed "add.png"
};
const unsigned char ra2_ribbon_icon_amove[] = {
#embed "amove.png"
};
const unsigned char ra2_ribbon_icon_guard[] = {
#embed "guard.png"
};
const unsigned char ra2_ribbon_icon_keys[] = {
#embed "keys.png"
};
const unsigned char ra2_ribbon_icon_esc[] = {
#embed "esc.png"
};
const unsigned char ra2_ribbon_icon_stop[] = {
#embed "stop.png"
};
const unsigned char ra2_ribbon_icon_scatter[] = {
#embed "scatter.png"
};
const unsigned char ra2_ribbon_icon_grid[] = {
#embed "grid.png"
};
const unsigned char ra2_crate_icon[] = {
#embed "crate.png"
};
const unsigned char ra2_ribbon_icon_base[] = {
#embed "base.png"
};
const unsigned char ra2_ribbon_icon_pc[] = {
#embed "pc.png"
};
const unsigned int ra2_ribbon_icon_fire_size = sizeof ra2_ribbon_icon_fire;
const unsigned int ra2_ribbon_icon_move_size = sizeof ra2_ribbon_icon_move;
const unsigned int ra2_ribbon_icon_add_size = sizeof ra2_ribbon_icon_add;
const unsigned int ra2_ribbon_icon_amove_size = sizeof ra2_ribbon_icon_amove;
const unsigned int ra2_ribbon_icon_guard_size = sizeof ra2_ribbon_icon_guard;
const unsigned int ra2_ribbon_icon_keys_size = sizeof ra2_ribbon_icon_keys;
const unsigned int ra2_ribbon_icon_esc_size = sizeof ra2_ribbon_icon_esc;
const unsigned int ra2_ribbon_icon_stop_size = sizeof ra2_ribbon_icon_stop;
const unsigned int ra2_ribbon_icon_scatter_size = sizeof ra2_ribbon_icon_scatter;
const unsigned int ra2_ribbon_icon_grid_size = sizeof ra2_ribbon_icon_grid;
const unsigned int ra2_crate_icon_size = sizeof ra2_crate_icon;
const unsigned int ra2_ribbon_icon_base_size = sizeof ra2_ribbon_icon_base;
const unsigned int ra2_ribbon_icon_pc_size = sizeof ra2_ribbon_icon_pc;
