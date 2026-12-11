// Preferences for the Earth Metric Time Clock extension (GNOME 45+, libadwaita 1.4+).
// Never opened: the extension itself ran in GNOME Shell 46 on CI, this window did not. See ../../STATUS.md.

import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import Gtk from 'gi://Gtk';

import {ExtensionPreferences} from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

const MODES = ['augment', 'replace'];
const FORMS = ['stamp', 'short', 'time'];

export default class EmtClockPreferences extends ExtensionPreferences {
    fillPreferencesWindow(window) {
        const settings = this.getSettings();

        const page = new Adw.PreferencesPage();
        const group = new Adw.PreferencesGroup({
            title: 'Top bar',
            description: 'Earth Metric Time is one decimal clock for the whole Earth. ' +
                'The day starts at 00:00 UTC; 534emt is 53.4 % of the way through it.',
        });
        page.add(group);
        window.add(page);

        const modeRow = new Adw.ComboRow({
            title: 'Placement',
            subtitle: 'Beside the usual clock, or instead of it',
            model: Gtk.StringList.new(['Beside the clock', 'Instead of the clock']),
            selected: Math.max(0, MODES.indexOf(settings.get_string('mode'))),
        });
        modeRow.connect('notify::selected', row => settings.set_string('mode', MODES[row.selected]));
        group.add(modeRow);

        const formRow = new Adw.ComboRow({
            title: 'Show',
            model: Gtk.StringList.new(['Stamp: 2026@346.534', 'Short stamp: @346.534', 'Time alone: 534emt']),
            selected: Math.max(0, FORMS.indexOf(settings.get_string('form'))),
        });
        formRow.connect('notify::selected', row => settings.set_string('form', FORMS[row.selected]));
        group.add(formRow);

        const precisionRow = new Adw.SpinRow({
            title: 'Fraction digits',
            subtitle: '3 changes every 86.4 s; 5 is where a seconds hand would be',
            adjustment: new Gtk.Adjustment({lower: 3, upper: 5, step_increment: 1, page_increment: 1}),
        });
        settings.bind('precision', precisionRow, 'value', Gio.SettingsBindFlags.DEFAULT);
        group.add(precisionRow);
    }
}
