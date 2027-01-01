// SPDX-License-Identifier: GPL-3.0-or-later
// The host's app hooks for yr-native (lane Y7; platform/sdl/host.cpp declares weak defaults, the
// RA2 game's strong ones are native/link/app_hooks.cpp): the touch layer's map pan and the
// settings' save, written against the YR tree's own classes.
//   ra2_native_scroll_map: a swipe over the tactical view (touch.cpp; trackpad panning on the Mac)
//     moves the view by the fingers' pixels: Tactical::Get_Tactical_Position (gamemd.exe
//     0x006D6170) and Set_Tactical_Position (0x006D6000, which clamps to the map and flags the
//     redraw), as the RA2 hook does with RA2's (0x006A67B0, 0x006A6640). Without it a swipe over
//     the map turned the wheel.
//   ra2_native_team_button_at (lane Y15): the command-bar team button (1-3) under a game pixel,
//     else 0, for the touch host's hold on a team button (platform/sdl/touch.cpp): the bar's buttons
//     (tab.cpp FUN_006CFD40, gamemd.exe's button of a command; Team01..Team03 commands
//     DAT_00B0CC20..DAT_00B0CD28) while the bar is open (TabClass::ThumbActive), as the RA2 hook.
//   ra2_native_command: the touch toolbar's Stop, Scatter and Base (platform/sdl/host.cpp):
//     a command of AllCommands by unique name.
//   ra2_native_save_settings: RA2MD.INI saved as the main menu's Exit Game does
//     (GameOptionsClass::Save_Settings).
//   yr_native_main_loop / yr_native_play_over (fixups.json, conquer.cpp's game loop): the host's
//     per-frame work and in-play mark, as the RA2 game's Main_Loop seam gives them
//     (link/harness_skirmish.cpp): ra2_enh_in_play (the touch toolbar shows in play only) and
//     ra2port_frame (the host's frame: the touch layer's held buttons and pans, the input
//     script's frame-numbered lines, the frame-rate line). Main_Loop's result is returned as is.
#include "always.h"
#include "geometry.h"
#include "tactical.h"
#include "_tactica.h"
#include "goptions.h"
#include "globals.h"
#include "mainloop.h"
#include "saveload.h"
#include "mouse.h"
#include "shapebtn.h"
#include "session.h"
#include "command.h"
#include "_command.h"
#include "conquer.h"
#include "techno.h"	// the tile (ArrangeObject below): Player_Assign_Mission, Can_Player_Move
#include "map.h"	// Map's cells and Nearby_Location
#include "mission.hh"	// MISSION_MOVE
#include "cell.h"		// complete CellClass (Map[cell] -> AbstractClass conversions)
#include "sun.h"		// MAP_CELL_W/H bounds for the tile helper
#include "inline.h"		// ccrand.h -> Random_Pick (safe-crate whitelist pick)

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern "C" void ra2_enh_in_play(int on);   // platform/sdl/enhancements.cpp
extern "C" void ra2port_frame(int frame);  // port/src/run_progress.cpp
extern "C" void ra2port_progress(const char *milestone, const char *detail);   // port/src/run_progress.cpp
extern "C" int ra2port_skirmish_frames(void);                                   // the same: --frames=N

// The pan does nothing while the game ignores the player's input (IgnoreInput, gamemd.exe 0x00A8ED9C, the
// variable ra2-decomp also names UserInputLocked: a mission's locked intro, the LOCK_INPUT trigger action 0x006E2660 ->
// Lock_Scenario_Input 0x00684240, until its unlock), as the original's own edge and drag scrolling refuse then
// (ScrollClass::Scroll_AI 0x00692F30); it is taken (1) and dropped, not turned into sidebar wheel notches (lane N32,
// Red Alert 2's lane N31 carried over).
extern "C" int ra2_native_scroll_map(int, int, int dx, int dy)
{
    Tactical *tactical = TacticalMap;
    if (!tactical) return 0;
    if (IgnoreInput) {
        static int last = -1000;
        if (Frame - last > 30 || Frame < last) fprintf(stderr, "scroll: input locked (frame %d): the pan is ignored\n", Frame);
        last = Frame;
        return 1;
    }
    Point2D view = tactical->Get_Tactical_Position();
    view.X += dx;
    view.Y += dy;
    tactical->Set_Tactical_Position(view);
    return 1;
}

extern MouseClass Map;
extern int DAT_00B0CC20;   // tab.cpp: the Team01 command
extern int DAT_00B0CD28;   // tab.cpp: the Team03 command
ShapeButtonClass * __fastcall FUN_006CFD40(int button);   // tab.cpp (gamemd.exe 0x006CFD40)

extern "C" int ra2_native_team_button_at(int x, int y)
{
	if (!Map.ThumbActive) return 0;
	for (int command = DAT_00B0CC20; command >= 0 && command <= DAT_00B0CD28; command++) {
		ShapeButtonClass * button = FUN_006CFD40(command);
		if (button && button->Is_Enabled() && x >= button->X && x < button->X + button->Width &&
			y >= button->Y && y < button->Y + button->Height) {
			return command - DAT_00B0CC20 + 1;
		}
	}
	return 0;
}

// Lane P108: the touch host's command-bar snap (platform/sdl/host.cpp touch_snap), as the RA2 game's
// (ra2/glue/tab_native.inc, zoom_native.inc).
//   ra2_native_command_bar_buttons: the rectangles (X, Y, Width, Height, game pixels) of the bar's buttons a
//     click can reach now: the commands' buttons (FUN_006CFD40, TabClass::Get_Button) in the gadget list (shown
//     while the bar is open; a greyed one is listed too, so a tap beside it is not sent to its neighbour) and the
//     thumb shown (ButtonA, the close thumb, on the open bar; ButtonB, the open thumb, on the closed one).
//   ra2_native_object_at: would a click at this game pixel take a techno (Tactical::Get_Selectable_Object,
//     the click's own pick; terrain objects do not count)? Its RTTI + 1, else 0 (also outside the view).
struct CommandBarStatics {   // tab.cpp
	static ShapeButtonClass Buttons[25];
	static ShapeButtonClass ButtonA;
	static ShapeButtonClass ButtonB;
};
extern Rect TacticalRect;   // the view rectangle (DSurface::ViewBounds)
static bool Bar_In_Gadget_List(GadgetClass const * gadget)
{
	for (GadgetClass * g = GScreenClass::Buttons; g != NULL; g = (GadgetClass *)g->Get_Next()) {
		if (g == gadget) return true;
	}
	return false;
}
extern "C" int ra2_native_command_bar_buttons(int * rects, int max)
{
	ShapeButtonClass * found[12];
	int count = 0;
	if (Map.ThumbActive) {
		for (int command = 0; command < 11; command++) {
			ShapeButtonClass * button = FUN_006CFD40(command);
			bool twice = false;
			for (int k = 0; k < count; k++) twice = twice || found[k] == button;
			if (button != NULL && !twice && Bar_In_Gadget_List(button)) found[count++] = button;
		}
	}
	ShapeButtonClass * thumb = Map.ThumbActive ? &CommandBarStatics::ButtonA : &CommandBarStatics::ButtonB;
	if (Bar_In_Gadget_List(thumb)) found[count++] = thumb;
	int n = 0;
	for (; n < count && n < max; n++) {
		rects[4 * n + 0] = found[n]->X;
		rects[4 * n + 1] = found[n]->Y;
		rects[4 * n + 2] = found[n]->Width;
		rects[4 * n + 3] = found[n]->Height;
	}
	return n;
}
extern "C" int ra2_native_object_at(int x, int y)
{
	Tactical * tactical = TacticalMap;
	Rect const & view = TacticalRect;
	if (tactical == NULL || x < view.X || y < view.Y || x >= view.X + view.Width || y >= view.Y + view.Height) return 0;
	ObjectClass * object = tactical->Get_Selectable_Object(Point2D(x - view.X, y - view.Y));
	return object != NULL && object->Is_Techno() ? object->What_Am_I() + 1 : 0;
}

// Test scaffolding (lane N3): an input script's point "@cmd=<command>" is the middle of the command
// bar's button for that command (ra2port_set_point_resolver, port/src/run_progress.cpp; the host
// asks it for any point that is not "@team=N"). Known commands: the bar's buttons the tests press.
// "@node=N" is the N-th planned node (yr_harness_node_point); "@thumb" the middle of the bar's thumb
// button shown now (the close thumb while the bar is open, the open thumb while it is closed); "@unit=ID" the
// player's first techno of type ID on the view.
extern int DAT_00B0CB38;   // tab.cpp: the TypeSelect command
extern int DAT_00B0CB3C;   // tab.cpp: the Beacon command
extern int DAT_00B0CC1C;   // tab.cpp: the PlanningMode command
extern "C" int yr_harness_node_point(int n, int *x, int *y);   // glue/yr_harness.cpp: "@node=N" (lane N23)
extern "C" int yr_harness_thumb_point(int *x, int *y);           // glue/yr_harness.cpp: "@thumb" (lane N27)
extern "C" int yr_harness_unit_point(char const *id, int *x, int *y);   // glue/yr_harness.cpp: "@unit=ID" (lane P19)
extern "C" int yr_step_resolve_point(char const *spec, int *x, int *y);  // glue/yr_stepserver.cpp: "@^ID", "@=X,Y" ... (lane P50)
static int Resolve_Bar_Point(const char *spec, int *x, int *y)
{
	if (!strncmp(spec, "unit=", 5)) return yr_harness_unit_point(spec + 5, x, y);
	if (!strncmp(spec, "node=", 5)) return yr_harness_node_point(atoi(spec + 5), x, y);
	if (!strcmp(spec, "thumb")) return yr_harness_thumb_point(x, y);
	if (strncmp(spec, "cmd=", 4)) return yr_step_resolve_point(spec, x, y);   // glue/yr_stepserver.cpp (lane P50)
	if (!Map.ThumbActive) return 0;
	int command = -1;
	if (!strcmp(spec + 4, "TypeSelect")) command = DAT_00B0CB38;
	else if (!strcmp(spec + 4, "Beacon")) command = DAT_00B0CB3C;
	else if (!strcmp(spec + 4, "PlanningMode")) command = DAT_00B0CC1C;
	ShapeButtonClass * button = command >= 0 ? FUN_006CFD40(command) : NULL;
	if (button == NULL || !button->Is_Enabled()) {
		fprintf(stderr, "input-script: no command bar button for %s (command %d)\n", spec, command);
		return 0;
	}
	*x = button->X + button->Width / 2;
	*y = button->Y + button->Height / 2;
	return 1;
}
extern "C" void ra2port_set_point_resolver(int (*resolver)(const char *spec, int *x, int *y));   // port/src/run_progress.cpp
static int const bar_point_registered = (ra2port_set_point_resolver(Resolve_Bar_Point), 0);

// The touch app's on-screen keyboard for the game's own text entry (lane N3; the RA2 game's hooks are
// native/link/native_text_entry.cpp, the host's weak defaults platform/sdl/host.cpp). Not original code.
//   ra2_native_new_edit_focused: Yuri's Revenge's player-name fields are a dialog's Edit that
//     OwnerDraw's FUN_0060F320 (gamemd.exe 0x0060F320) hides and replaces with a ListBox carrying a
//     NewEditLink ("NewEdit") in its GWL_USERDATA, drawn and typed into by OwnerDraw::NewEditHandler.
//     The focus is such a list box and it is shown. (The user's Duo report, 2026-11-19: the keyboard
//     did not come up in the skirmish name field; port/src/user32.cpp answered only for windows of
//     the classes Edit and NewEdit.)
//   ra2_native_message_edit_open: the edit line the game draws in the message list for chat and
//     beacon text (Session.Messages, MessageListClass::IsEdit) is open.
struct NewEditLink {   // ownrdraw.cpp (gamemd.exe 0x0060F320)
	const char *className;
	LONG style;
};
extern "C" intptr_t ra2port_get_window_ptr(const volatile void *window, int index);   // port/src/user32.cpp
extern "C" int ra2_native_new_edit_focused(void)
{
	HWND focus = GetFocus();
	if (!focus || !IsWindowVisible(focus)) return 0;
	NewEditLink const *link = (NewEditLink const *)ra2port_get_window_ptr(focus, -21);   // GWL_USERDATA
	return link && link->className && !strcmp(link->className, "NewEdit");
}
extern "C" int ra2_native_message_edit_open(void)
{
	return Session.Messages.Is_Edit() ? 1 : 0;
}

extern "C" void ra2_native_save_settings(void)
{
    Options.Save_Settings();
}

// Test harness (lane Y9; RA2's link/harness_save.cpp, test scaffolding, never game behaviour):
// RA2_NATIVE_SAVE_AT=<frame>[,<file>] saves the game at that loop frame as the options menu's
// Save ends in (Save_Game), under <file> (default SAVE0001.SAV) in the game's write folder.
static void yr_native_harness_save(int frame)
{
    static int at = -2;
    static char file[64] = "SAVE0001.SAV";
    if (at == -2) {
        at = -1;
        if (char const *env = getenv("RA2_NATIVE_SAVE_AT")) {
            at = atoi(env);
            if (char const *comma = strchr(env, ',')) snprintf(file, sizeof file, "%s", comma + 1);
        }
    }
    if (at < 0 || frame != at) return;
    bool saved = Save_Game(file, L"Native harness save", false);
    char detail[128];
    snprintf(detail, sizeof detail, "frame %d: %s %s", frame, saved ? "saved" : "save failed", file);
    fprintf(stderr, "harness-save: %s\n", detail);
    ra2port_progress("harness-save", detail);
}

void yr_native_harness_frame(int frame);
extern "C" void yr_step_server_frame(int frame);   // glue/yr_stepserver.cpp (lane P50)

void Yr_Map_Zoom_Frame();   // glue/yr_map_zoom.cpp: a zoom gesture's step (lane N18)
void Yr_Map_Zoom_End();     // glue/yr_map_zoom.cpp: play is over (lane N21)
bool yr_native_main_loop(void)
{
    static int frames = 0;
    ra2_enh_in_play(1);
    bool over = Main_Loop();
    // Main_Loop returned true (won, lost, restarted or aborted: the game loop's end check runs next):
    // play is over and a zoomed game's last frame is cleared, as Red Alert 2 does at the same point
    // (link/native_map_zoom.cpp Native_Map_Zoom_End). Only marking play over (before lane N21) showed
    // that frame whole until the end check cleared it, or, after Abort Mission, through Do_Abort's
    // wait: the zoomed map small in the screen's top left corner (the user's Duo report, 2026-11-20).
    if (over) Yr_Map_Zoom_End();
    else Yr_Map_Zoom_Frame();
    ra2port_frame(++frames);
    yr_native_harness_save(frames);
    yr_native_harness_frame(frames);   // yr_harness.cpp: RA2_NATIVE_ORDERS, RA2_NATIVE_FORCE_END (lane Y12)
    yr_step_server_frame(frames);      // yr_stepserver.cpp: the step server (RA2_NATIVE_STEP, _REPLAY; lane P50)
    // --run-to=frames --frames=N (lane Y10, as the RA2 game's Main_Loop seam): N frames of a game
    // started from the menus, or loaded (--load-save: the count starts with the loaded game).
    if (frames == ra2port_skirmish_frames()) {
        char detail[16];
        snprintf(detail, sizeof detail, "%d", frames);
        ra2port_progress("frames", detail);
    }
    return over;
}

void yr_native_play_over(void)
{
    ra2_enh_in_play(0);
}

// port/src/user32.cpp's question after a focus change (lane Y11, as native/link/app_hooks.cpp answers
// it for Red Alert 2): is the game's screen redraw mark still set? Yuri's Revenge's mark is the same
// SurfacesRestored (msengine.cpp sets it on WM_ACTIVATEAPP, init.cpp's menu redraw clears it).
// Without this hook the one-game app's Yuri's Revenge engine had a link-closure trap here and
// aborted whenever the app lost focus in the menus (user report 2026-11-17, the Duo's log).
extern bool SurfacesRestored;
extern "C" int ra2port_game_redraw_pending(void)
{
    return SurfacesRestored ? 1 : 0;
}

// The touch app hides the game's own cursor (lane Y11, user report 2026-11-17: a cursor showed on
// taps in Yuri's Revenge; Red Alert 2's hook is native/link/native_touch_cursor.cpp, Scout1249): one
// extra Hide_Mouse whenever the cursor is shown keeps its nesting count below zero, so the game's
// balanced hide/show pairs leave it hidden. Nothing else changes. The host calls it as it pumps events.
#include "xmouse.h"
extern Mouse *MouseCursor;      // gamemd.exe 0x00887640, WinMain's WWMouseClass
static bool cursor_held_hidden = false;
extern "C" int ra2_native_hide_game_cursor(void)
{
    if (!MouseCursor) return 0;
    if (!MouseCursor->Is_Hidden()) {
        MouseCursor->Hide_Mouse();
        cursor_held_hidden = true;
    }
    return 1;
}

// A mouse on a touch host (issue 56): the one extra hide above undone. There is never more than one: it is made only
// while the cursor is shown, so none was outstanding.
extern "C" int ra2_native_show_game_cursor(void)
{
    if (!MouseCursor) return 0;
    if (cursor_held_hidden) MouseCursor->Show_Mouse();
    cursor_held_hidden = false;
    return 1;
}

// The GRID ribbon button (platform/sdl/host.cpp press_toggle, lane A5; the user's request, Redmi Note 14),
// as the RA2 hook's (ra2/glue/mainloop_native.inc): arrange the selected mobile technos in a rectangular
// tile about their centre -- 9 selected make a 3x3 tile -- instead of scattering them. A native addition,
// not an original command (like CheatMoney below): each unit is given an ordinary MOVE order to its tile
// cell (Player_Assign_Mission, as a click move gives one: a MEGAMISSION event through Queue_Mission), so
// the orders replicate in network games. Buildings and aircraft are left out (they do not tile on the
// ground). The units keep their relative order (sorted by cell, dealt into the tile row by row), so they
// move to nearby cells and do not cross the tile; a short last row is centred in the tile.
static int YR_Arrange_Selected(void)
{
	if (CurrentObject.Count() == 0) return 1;
	TechnoClass **units = new TechnoClass *[CurrentObject.Count()];
	Cell *cells = new Cell[CurrentObject.Count()];
	int count = 0;
	int i;
	long sum_x = 0, sum_y = 0;
	for (i = 0; i < CurrentObject.Count(); ++i) {
		ObjectClass *object = CurrentObject[i];
		if (object == NULL || !object->Is_Techno()) continue;
		TechnoClass *techno = (TechnoClass *)object;
		if (!techno->Can_Player_Move() || techno->Fetch_RTTI() == RTTI_BUILDING || techno->Fetch_RTTI() == RTTI_AIRCRAFT) continue;
		Cell at = techno->Center_Coord().As_Cell();
		units[count] = techno;
		cells[count] = at;
		sum_x += at.X;
		sum_y += at.Y;
		++count;
	}
	if (count < 2) {
		fprintf(stderr, "arrange: %d movable selected, nothing to arrange\n", count);
		delete[] units;
		delete[] cells;
		return 1;
	}
	// The tile about the selection's centre: columns the square root rounded up (9 -> 3x3, 10 -> 4x3).
	int cols = 1;
	while (cols * cols < count) ++cols;
	int rows = (count + cols - 1) / cols;
	Cell anchor((int)(sum_x / count), (int)(sum_y / count));
	// Row-major by cell (north-west first); insertion sort: a selection is at most a few hundred.
	for (i = 1; i < count; ++i) {
		TechnoClass *unit = units[i];
		Cell at = cells[i];
		int j = i - 1;
		while (j >= 0 && (cells[j].Y > at.Y || (cells[j].Y == at.Y && cells[j].X > at.X))) {
			units[j + 1] = units[j];
			cells[j + 1] = cells[j];
			--j;
		}
		units[j + 1] = unit;
		cells[j + 1] = at;
	}
	bool was_voice_allowed = AllowVoice;	// one order to the tile, not a voice per unit
	AllowVoice = false;
	int ordered = 0;
	for (i = 0; i < count; ++i) {
		int row = i / cols;
		int in_row = (row == rows - 1) ? count - row * cols : cols;
		Cell slot(anchor.X - cols / 2 + (cols - in_row) / 2 + i % cols, anchor.Y - rows / 2 + row);
		// Is_Valid itself does no range check (map.cpp: Array[cellnum] direct), so a slot past
		// the array edge would read out of bounds: bounds first (512x512, sun.h).
		bool slot_valid = slot.X >= 0 && slot.X < MAP_CELL_W && slot.Y >= 0 && slot.Y < MAP_CELL_H && Map.Is_Valid(slot);
		if (!slot_valid) {
			// Off the map (the tile hangs over an edge): the nearest passable cell to the centre instead.
			TechnoClass *techno = units[i];
			Cell found = Map.Nearby_Location(anchor, techno->Techno_Type_Class()->Speed, -1, MZONE_NORMAL,
			                                techno->IsOnBridge, Point2D(1, 1), false, false, false, true, Cell(0, 0), false);
			if (found == CELL_NONE) continue;
			slot = found;
		}
		if (units[i]->Player_Assign_Mission(MISSION_MOVE, NULL, &Map[slot], &Map[cells[i]])) ++ordered;
	}
	AllowVoice = was_voice_allowed;
	fprintf(stderr, "arrange: %d of %d selected in a %dx%d tile at %d,%d\n", ordered, count, cols, rows, anchor.X, anchor.Y);
	delete[] units;
	delete[] cells;
	return 1;
}

// The crate drop (platform/sdl/host.cpp press_cheat_crate, Enhancements > Crate drop): drop one crate
// at free space next to the current selection. safe == true -> a safe goodie crate only (whitelist,
// no explosions/gas/ICBM/napalm/darkness/tiberium/ion-storm); safe == false -> any goodie crate
// (powerup 20 = random by the crate share odds, includes traps). Nothing selected or no valid free
// space: no drop. The cell is bounds-checked before PlacePowerupCrate so it can never land off-map.
// Dropped crates are one-shot: they expire and vanish without respawning elsewhere, so they never
// increase the total number of crates on the map.
static int YR_Drop_Crate_Next_To_Selected(bool safe)
{
	if (CurrentObject.Count() == 0) return 0;
	// Anchor on the first selected movable, player-movable ground unit (buildings and aircraft stay).
	Cell anchor = CELL_NONE;
	for (int i = 0; i < CurrentObject.Count(); ++i) {
		ObjectClass *object = CurrentObject[i];
		if (object == NULL || !object->Is_Techno()) continue;
		TechnoClass *techno = (TechnoClass *)object;
		if (!techno->Can_Player_Move()) continue;
		if (techno->Fetch_RTTI() == RTTI_BUILDING || techno->Fetch_RTTI() == RTTI_AIRCRAFT) continue;
		anchor = techno->Center_Coord().As_Cell();
		break;
	}
	if (anchor == CELL_NONE) return 0;
	// A walkable, overlay-free cell right next to the anchor.
	Cell at = Map.Nearby_Location(anchor, SPEED_TRACK, -1, MZONE_NORMAL, false,
	                              Point2D(1, 1), true, false, false, true, Cell(0, 0), false);
	if (at == CELL_NONE) return 0;
	// Never off-map: bounds-check before PlacePowerupCrate reads Map[at] directly.
	if (at.X < 0 || at.X >= MAP_CELL_W || at.Y < 0 || at.Y >= MAP_CELL_H || !Map.Is_Valid(at)) return 0;
	int powerup;
	if (safe) {
		// Safe whitelist: beneficial goodies only, no traps (explosion, gas, ICBM, napalm,
		// darkness, ion storm, tiberium).
		static const int SAFE_CRATES[] = {
			CRATE_MONEY, CRATE_UNIT, CRATE_HEAL_BASE, CRATE_CLOAK, CRATE_SQUAD,
			CRATE_REVEAL, CRATE_ARMOR, CRATE_SPEED, CRATE_FIREPOWER,
			CRATE_INVULN, CRATE_VETERAN, CRATE_POD
		};
		powerup = SAFE_CRATES[Random_Pick(0, (int)(sizeof(SAFE_CRATES) / sizeof(SAFE_CRATES[0])) - 1)];
	} else {
		powerup = 20;   // 20: past CRATE_COUNT -> random goodie (includes traps)
	}
	// One-shot: regenerate = false so the crate never respawns at a random map location.
	if (!Map.PlacePowerupCrate(at, powerup, false)) return 0;  // no free crate slot: nothing
	fprintf(stderr, "crate: dropped %s crate next to selection at %d,%d\n",
	        safe ? "safe" : "trap", at.X, at.Y);
	return 1;
}

// ra2_native_command: the touch toolbar's commands, as the RA2 hook (ra2/glue/mainloop_native.inc):
// a keyboard command by its unique name (AllCommands, Execute with key 0). On the game's thread; nothing while input is locked (IgnoreInput).
extern "C" int ra2_native_command(const char * name)
{
	if (!name) return 0;
	if (IgnoreInput) return 1;
	// The tile (above): the GRID ribbon button's ArrangeObject.
	if (!strcmp(name, "ArrangeObject")) return YR_Arrange_Selected();
	// The money cheat (platform/sdl/host.cpp press_cheat_money, Enhancements > Money cheat):
	// CheatMoney<amount> adds to the local player's funds (the game's Refund_Money).
	if (!strncmp(name, "CheatMoney", 10)) {
		int amount = atoi(name + 10);
		if (PlayerPtr) PlayerPtr->Refund_Money(amount > 0 ? amount : 1000);
		return 1;
	}
	// The crate drop (platform/sdl/host.cpp press_cheat_crate, Enhancements > Crate drop):
	// DropCrateSafe drops a safe goodie crate, DropCrateTrap drops a random crate next to the
	// selection. Both are one-shot: they never respawn elsewhere.
	if (!strcmp(name, "DropCrateSafe")) return YR_Drop_Crate_Next_To_Selected(true);
	if (!strcmp(name, "DropCrateTrap")) return YR_Drop_Crate_Next_To_Selected(false);
	for (int i = 0; i < AllCommands.Count(); ++i) {
		CommandClass const * command = AllCommands[i];
		if (command && !strcmp(command->Get_Unique_Name(), name)) {
			command->Execute(0);
			return 1;
		}
	}
	return 0;
}
