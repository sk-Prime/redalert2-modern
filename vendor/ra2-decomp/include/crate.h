// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright 2026 ra2-decomp contributors
// Copyright 2025 Electronic Arts Inc.; 2026 OpenTS contributors
// Derived from Electronic Arts source code; EA's GPL Section 7 terms apply (COPYING.md).
//
// Overlays vendor/tibsun/code/crate.h for the YR build (yr/tools/yr_units.py: ra2-decomp's
// include/ over TibSun's headers). Adds the Regenerate flag so player-dropped crates are
// one-shot and never respawn at a random map location.

#pragma once

#include "coord.h"
#include "ftimer.h"
#include "globals.h"
#include "timer.h"


class CrateClass {
	public:
		CrateClass(void) : Timer(NoInitClass()), Location(0,0), Regenerate(true) {}
		void Init(void) {Make_Invalid();}
		bool Create_Crate(Cell const & cell, bool regenerate = true);
		bool Is_Here(Cell const & cell) const {return(Is_Valid() && cell == Location);}
		bool Remove_It(void);
		bool Is_Expired(void) const {return(Is_Valid() && Timer == 0);}
		bool Is_Valid(void) const {return(Location != CELL_NONE);}
		bool WillRegenerate(void) const {return(Regenerate);}
		void SetRegenerate(bool on) {Regenerate = on;}

	private:
		static bool Put_Crate(Cell & cell);
		static bool Get_Crate(Cell const & cell);

		void Make_Invalid(void) {Location = CELL_NONE;Timer.Stop();}

		CDTimerClass<FrameTimerClass> Timer;

		/*
		 * This is the cell the crate overlay was placed in. It is CELL_NONE while this
		 * crate object is not tracking a crate at all, so it doubles as the validity flag
		 * for the whole object.
		 */
		Cell Location;

		/*
		 * When true (the default), MapClass::Logic regenerates this crate at a new random
		 * spot after its timer expires. Crates dropped by the player's crate-drop button
		 * are one-shot: they expire and vanish without respawning elsewhere, so they never
		 * increase the total number of crates on the map.
		 */
		bool Regenerate;
	};
