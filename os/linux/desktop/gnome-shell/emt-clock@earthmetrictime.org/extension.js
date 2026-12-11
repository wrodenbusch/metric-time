// Earth Metric Time Clock - GNOME Shell extension (GNOME 45+, ES modules).
//
// Written against the documented extension API (gjs.guide, GNOME 45-48). Loaded, enabled,
// switched between modes and disabled in a headless GNOME Shell 46 on CI; see ../../STATUS.md.
//
// It adds one St.Label to the top bar, beside the stock clock label ("augment") or
// in place of it ("replace"), and redraws it exactly when its last digit changes.
// It reaches into one private member of the shell, dateMenu._clockDisplay; if that
// is missing in some future version it falls back to its own panel button.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import St from 'gi://St';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

import {emtFormatStamp, emtFormatShort, emtFormatTime, emtMsUntilNextTick} from './emt.js';

export default class EmtClockExtension extends Extension {
    enable() {
        this._settings = this.getSettings();
        this._settingsChangedId = this._settings.connect('changed', () => this._apply());

        this._label = new St.Label({
            style_class: 'emt-clock-label',
            y_align: Clutter.ActorAlign.CENTER,
        });

        const dateMenu = Main.panel.statusArea.dateMenu;
        this._clockDisplay = dateMenu?._clockDisplay ?? null;
        const box = this._clockDisplay?.get_parent() ?? null;
        if (box) {
            // same box as the stock clock label, right after it
            box.insert_child_above(this._label, this._clockDisplay);
            this._ownButton = null;
        } else {
            // fallback: a button of our own in the centre of the panel
            this._clockDisplay = null;
            this._ownButton = new PanelMenu.Button(0.5, this.metadata.name, true);
            this._ownButton.add_child(this._label);
            Main.panel.addToStatusArea(this.uuid, this._ownButton, 1, 'center');
        }

        this._timeoutId = 0;
        this._apply();
    }

    disable() {
        if (this._timeoutId) {
            GLib.Source.remove(this._timeoutId);
            this._timeoutId = 0;
        }
        if (this._settingsChangedId) {
            this._settings.disconnect(this._settingsChangedId);
            this._settingsChangedId = 0;
        }
        if (this._clockDisplay)
            this._clockDisplay.show();
        this._label?.destroy();
        this._label = null;
        this._ownButton?.destroy();
        this._ownButton = null;
        this._clockDisplay = null;
        this._settings = null;
    }

    // Re-read the settings, redraw, and restart the timer.
    _apply() {
        if (this._clockDisplay) {
            if (this._settings.get_string('mode') === 'replace')
                this._clockDisplay.hide();
            else
                this._clockDisplay.show();
        }
        if (this._timeoutId) {
            GLib.Source.remove(this._timeoutId);
            this._timeoutId = 0;
        }
        this._tick();
    }

    _text(nowMs, precision) {
        switch (this._settings.get_string('form')) {
        case 'short':
            return emtFormatShort(nowMs, precision);
        case 'time':
            return emtFormatTime(nowMs, precision);
        default:
            return emtFormatStamp(nowMs, precision);
        }
    }

    _tick() {
        const precision = this._settings.get_int('precision');
        const nowMs = Date.now();
        this._label.set_text(this._text(nowMs, precision));
        // sleep until the last digit changes; a few ms late is better than early
        const waitMs = emtMsUntilNextTick(nowMs, precision) + 5;
        this._timeoutId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, waitMs, () => {
            this._timeoutId = 0;
            this._tick();
            return GLib.SOURCE_REMOVE;
        });
    }
}
