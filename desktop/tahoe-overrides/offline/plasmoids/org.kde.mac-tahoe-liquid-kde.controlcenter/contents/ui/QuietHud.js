// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: one record, shared by every volume slider in Control Center, of
// the volume HUD switches (plasmaparc [General] VolumeOsd, MuteOsd) while
// Control Center holds them off; the last holder to let go puts them back.
.pragma library

var saved = null;
var holds = 0;

function hold(config) {
    if (holds++ === 0 && saved === null) {
        saved = { volume: config.volumeOsd, mute: config.muteOsd };
        config.volumeOsd = false;
        config.muteOsd = false;
        config.save();
    }
}

function release(config) {
    if (holds > 0)
        holds--;
    if (holds === 0 && saved !== null) {
        config.volumeOsd = saved.volume;
        config.muteOsd = saved.mute;
        config.save();
        saved = null;
    }
}
