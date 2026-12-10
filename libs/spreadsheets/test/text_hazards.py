#!/usr/bin/env python3
"""Experiment (SPEC section 4): what does LibreOffice Calc do with text shaped like an Earth
Metric Time stamp? Three ways in:

  typed   real key presses (xdotool) into a visible Calc window on a virtual display, so that
          AutoInput / AutoCorrect / URL recognition run exactly as for a person typing;
  api     XCell.setFormula, which applies Calc's number recognition but no AutoCorrect;
  csv     a .csv file opened with the default import options.

For every cell it prints the resulting type, the stored content and any hyperlink field.
It asserts only the properties the documentation relies on; everything else is reported.
"""
import os
import subprocess
import sys
import time

import uno
from com.sun.star.beans import PropertyValue
from com.sun.star.table.CellContentType import TEXT, VALUE, FORMULA, EMPTY

OUT = os.environ.get("EMT_OUT", "/out")
SAMPLES = ["2026@346.534", "2026@046.534", "2026@100.5", "2026@346", "@346.534", ".534", "534emt", "534.12emt",
           "2026emt346.534", "mjd61384.534", "2026%40346.534", "0.0625d", "62.5md",
           "someone@example.com", "http://example.com"]
STAMPS = SAMPLES[:4]
SPACED = ["http://example.org ", "person@example.org ", "2026@346.534 ", "2026@046.534 ", "2026@100.5 ", "www.example.org "]
failures = []


def note(ok, label, detail=""):
    print(("ok   " if ok else "FAIL ") + label + (f" ({detail})" if detail else ""), flush=True)
    if not ok:
        failures.append(label)


def pv(name, value):
    p = PropertyValue()
    p.Name, p.Value = name, value
    return p


def describe(cell):
    kind = {TEXT.value: "text", VALUE.value: "number", FORMULA.value: "formula", EMPTY.value: "empty"}.get(cell.getType().value, "?")
    links = []
    try:
        # a hyperlink in a Calc cell is a URL text field inside the cell's text: walk the portions
        paragraphs = cell.createEnumeration()
        while paragraphs.hasMoreElements():
            portions = paragraphs.nextElement().createEnumeration()
            while portions.hasMoreElements():
                portion = portions.nextElement()
                if portion.TextPortionType == "TextField":
                    f = portion.TextField
                    if f.supportsService("com.sun.star.text.TextField.URL") or f.supportsService("com.sun.star.text.textfield.URL"):
                        links.append(f.URL)
    except Exception as e:      # reported, not hidden
        links.append(f"<could not read fields: {e}>")
    return kind, cell.getString(), cell.getFormula(), (cell.getValue() if kind == "number" else None), links


def show(title, sheet, rows):
    print(f"\n{title}")
    print(f"  {'input':22} {'type':8} {'shown as':22} {'stored':24} hyperlink")
    result = {}
    for i, text in enumerate(rows):
        kind, shown, formula, value, links = describe(sheet.getCellByPosition(0, i))
        stored = repr(value) if value is not None else formula
        print(f"  {text:22} {kind:8} {shown:22} {stored:24} {', '.join(links) if links else '-'}")
        result[text] = (kind, shown, links)
    return result


def main():
    proc = subprocess.Popen(
        ["soffice", "-env:UserInstallation=file:///tmp/emt-lo-profile-gui", "--norestore", "--nologo", "--nodefault",
         "--accept=socket,host=127.0.0.1,port=2003;urp;StarOffice.ComponentContext"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    local = uno.getComponentContext()
    resolver = local.ServiceManager.createInstanceWithContext("com.sun.star.bridge.UnoUrlResolver", local)
    ctx = None
    for _ in range(240):
        try:
            ctx = resolver.resolve("uno:socket,host=127.0.0.1,port=2003;urp;StarOffice.ComponentContext")
            break
        except Exception:
            time.sleep(0.25)
    if ctx is None:
        raise SystemExit("LibreOffice did not start")
    smgr = ctx.ServiceManager
    desktop = smgr.createInstanceWithContext("com.sun.star.frame.Desktop", ctx)
    try:
        # no start-up dialogs in the way of the keyboard
        cfg = smgr.createInstanceWithContext("com.sun.star.configuration.ConfigurationProvider", ctx)
        for path, name, value in (("/org.openoffice.Office.Common/Misc", "ShowTipOfTheDay", False),
                                  ("/org.openoffice.Setup/Product", "ooSetupLastVersion", None)):
            if value is None:
                continue
            upd = cfg.createInstanceWithArguments("com.sun.star.configuration.ConfigurationUpdateAccess", (pv("nodepath", path),))
            upd.setPropertyValue(name, value)
            upd.commitChanges()

        # ---- typed ---------------------------------------------------------------------------
        ac = cfg.createInstanceWithArguments("com.sun.star.configuration.ConfigurationUpdateAccess",
                                             (pv("nodepath", "/org.openoffice.Office.Common/AutoCorrect"),))
        names = list(ac.getElementNames())
        url_key = next((n for n in names if "inet" in n.lower() or "url" in n.lower()), None)
        print("AutoCorrect settings in a fresh profile: " + ", ".join(f"{n}={ac.getByName(n)}" for n in names if not hasattr(ac.getByName(n), "getElementNames")))
        if url_key is None:
            print("no URL-recognition switch found in the configuration; the second pass repeats the defaults")
        for label, force_url, as_text in (("default settings", None, False),
                                          ("default settings, column A formatted as Text beforehand", None, True),
                                          ("AutoCorrect 'URL Recognition' switched OFF", False, False)):
            if force_url is not None and url_key is not None:
                ac.setPropertyValue(url_key, force_url)
                ac.commitChanges()
                print(f"\n{url_key} set to {force_url}")
            doc = desktop.loadComponentFromURL("private:factory/scalc", "_blank", 0, ())
            time.sleep(3)
            if as_text:
                from com.sun.star.lang import Locale
                fmts = doc.NumberFormats
                key = fmts.queryKey("@", Locale("en", "US", ""), False)
                doc.Sheets.getByIndex(0).Columns.getByIndex(0).NumberFormat = key if key != -1 else fmts.addNew("@", Locale("en", "US", ""))
            doc.CurrentController.Frame.ContainerWindow.setFocus()
            ids = subprocess.run(["xdotool", "search", "--onlyvisible", "--name", "LibreOffice Calc"], capture_output=True, text=True).stdout.split()
            typed_ok = False
            sheet = doc.Sheets.getByIndex(0)
            if ids:
                subprocess.run(["xdotool", "windowfocus", ids[-1]], capture_output=True)
                time.sleep(0.5)
                for text in SAMPLES + SPACED:
                    # XTEST key events to the focused window: indistinguishable from a keyboard
                    subprocess.run(["xdotool", "type", "--delay", "25", text], check=False)
                    subprocess.run(["xdotool", "key", "Return"], check=False)
                    time.sleep(0.25)
                time.sleep(1)
                typed_ok = sheet.getCellByPosition(0, len(SAMPLES) - 1).getType().value != EMPTY.value
            if not typed_ok:
                print(f"\nTYPED ({label}): the key presses did not reach the Calc window in this environment; NOT exercised")
                note(False, f"typed ({label}): experiment ran")
                doc.close(True)
                continue
            typed = show(f"TYPED on the keyboard, one below the other in column A ({label}):", sheet, SAMPLES)
            for s in SAMPLES:
                kind, shown, links = typed[s]
                if shown != s or kind != "text" or links:
                    print(f"     FINDING typed {s!r}: stored as {kind} {shown!r}" + (f", hyperlink to {', '.join(links)}" if links else ""))
            # the same with a space typed before Enter
            print("  typed with a trailing space before Enter:")
            spaced = {}
            for i, text in enumerate(SPACED):
                kind, shown, formula, value, links = describe(sheet.getCellByPosition(0, len(SAMPLES) + i))
                spaced[text] = links
                print(f"  {text!r:24} {kind:8} {shown!r:24} hyperlink: {', '.join(links) if links else '-'}")
            for s in STAMPS[:3]:
                kind, shown, links = typed[s]
                note(kind == "text" and shown == s, f"typed ({label}) {s}: the characters are kept as text", f"{kind} {shown!r}")
                if force_url is False:
                    note(not links and not spaced[s + " "], f"typed ({label}) {s}: no hyperlink")
                elif not as_text:
                    # pinned so that a change in LibreOffice is noticed: this is the SPEC section 4 hazard
                    note(links == ["mailto:" + s], f"HAZARD (pinned) typed ({label}) {s}: LibreOffice turns it into a mailto hyperlink", str(links))
            if as_text:
                for s in STAMPS[:3]:
                    note(typed[s][2] == ["mailto:" + s], f"HAZARD (pinned) typed ({label}) {s}: a Text cell format does NOT prevent the hyperlink", str(typed[s][2]))
            # two more behaviours of the default settings that change what was typed
            note(typed["2026@346"][1] == "2026@346.534",
                 f"HAZARD (pinned) typed ({label}): AutoInput completes 2026@346 to the 2026@346.534 already in the column", typed["2026@346"][1])
            note(typed["mjd61384.534"][1] == "Mjd61384.534",
                 f"HAZARD (pinned) typed ({label}): AutoCorrect capitalises mjd61384.534", typed["mjd61384.534"][1])
            print(f"     typed ({label}): the clock face .534 is stored as " + typed[".534"][0] + f" {typed['.534'][1]!r}")
            doc.storeToURL(uno.systemPathToFileUrl(os.path.join(OUT, "typed.ods")), (pv("FilterName", "calc8"),))
            doc.close(True)

        # ---- api -----------------------------------------------------------------------------
        doc = desktop.loadComponentFromURL("private:factory/scalc", "_blank", 0, (pv("Hidden", True),))
        sheet = doc.Sheets.getByIndex(0)
        # positive control for the hyperlink detector used above: a link inserted on purpose is seen
        ctl = sheet.getCellByPosition(3, 0)
        field = doc.createInstance("com.sun.star.text.TextField.URL")
        field.Representation, field.URL = "person@example.org", "mailto:person@example.org"
        ctl.insertTextContent(ctl.createTextCursor(), field, False)
        note(describe(ctl)[4] == ["mailto:person@example.org"], "hyperlink detector: a deliberately inserted mailto link is detected", str(describe(ctl)[4]))
        for i, text in enumerate(SAMPLES):
            sheet.getCellByPosition(0, i).setFormula(text)
        api = show("SET THROUGH THE API with setFormula (number recognition as for typing, no AutoCorrect):", sheet, SAMPLES)
        for s in STAMPS:
            note(api[s][0] == "text" and api[s][1] == s, f"api {s}: stays text, unchanged", f"{api[s][0]} {api[s][1]!r}")
        doc.close(True)

        # ---- csv -----------------------------------------------------------------------------
        path = os.path.join(OUT, "hazards.csv")
        with open(path, "w", encoding="utf-8", newline="") as fh:
            for text in SAMPLES:
                fh.write(text + "\n")
        for label, options in (("default options", "44,34,76,1"), ("with 'detect special numbers' on", "44,34,76,1,,0,false,true")):
            doc = desktop.loadComponentFromURL(uno.systemPathToFileUrl(path), "_blank", 0,
                                               (pv("Hidden", True), pv("FilterName", "Text - txt - csv (StarCalc)"),
                                                pv("FilterOptions", options)))
            sheet = doc.Sheets.getByIndex(0)
            got = show(f"IMPORTED FROM CSV, {label}:", sheet, SAMPLES)
            for s in STAMPS:
                note(got[s][0] == "text" and got[s][1] == s and not got[s][2], f"csv ({label}) {s}: stays text, unchanged, no hyperlink",
                     f"{got[s][0]} {got[s][1]!r}")
            doc.close(True)
    finally:
        try:
            desktop.terminate()
        except Exception:
            pass
        try:
            proc.wait(timeout=30)
        except Exception:
            proc.kill()
    print()
    if failures:
        print(f"{len(failures)} TEXT-HAZARD CHECK(S) FAILED")
        return 1
    print("TEXT-HAZARD EXPERIMENT DONE")
    return 0


if __name__ == "__main__":
    sys.exit(main())
