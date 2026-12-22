# SPDX-License-Identifier: GPL-3.0-only
# Copyright (c) 2026 EPEY Pascal Chirac
"""Build the standalone, per-user Windows Installer for Bureau Pro.

Use Python 3.12 on Windows (msilib and the native Windows Installer API).
No build dependencies are installed on the recipient's computer.
"""

from __future__ import annotations

import argparse
import ctypes
from ctypes import wintypes
from pathlib import Path
import uuid
import warnings

warnings.filterwarnings("ignore", category=DeprecationWarning)
import msilib
from msilib import schema, sequence


PRODUCT = "Bureau Pro"
AUTHOR = "EPEY Pascal Chirac"
VERSION = "1.0.0"
LANGUAGE = "1036"
# Stable namespace for every release of this product. ProductCode is release-specific;
# ComponentId stays unchanged for resources with an unchanged installation path.
UPGRADE_NAMESPACE = uuid.UUID("af3c8b24-d042-45ee-bfc9-4afa315674c7")
BUILD_DIR = Path(__file__).resolve().parent
PAYLOAD_DIR = BUILD_DIR.parent / "payload"
OUTPUT = BUILD_DIR.parent / "dist" / f"BureauPro-{VERSION}.msi"
REGISTRY_KEY = r"Software\EPEY Pascal Chirac\Bureau Pro\Components"
INSTALL_LOCATION_KEY = r"Software\EPEY Pascal Chirac\Bureau Pro"

PAYLOAD_FILES = (
    ("GUI", "BureauPro.ps1", "BUREAU~1.PS1"),
    ("FileOrganizer", "Ranger_Bureau.ps1", "RANGER~1.PS1"),
    ("ShortcutOrganizer", "Ranger_Raccourcis.ps1", "RANGER~2.PS1"),
    ("ProductIcon", "BureauPro.ico", "BUREAUPR.ICO"),
    ("ProductLogo", "BureauPro.png", "BUREAUPR.PNG"),
    ("Readme", "Lisez-moi.txt", "LISEZM~1.TXT"),
    ("License", "LICENSE.txt", "LICENSE.TXT"),
)


def source_path(payload: Path, filename: str) -> Path:
    # The root license is the single canonical copy, also included in the MSI.
    return BUILD_DIR.parent / "LICENSE" if filename == "LICENSE.txt" else payload / filename


def guid(value: uuid.UUID) -> str:
    return "{" + str(value).upper() + "}"


def component_guid(name: str) -> str:
    return guid(uuid.uuid5(UPGRADE_NAMESPACE, "component/" + name))


def product_code() -> str:
    return guid(uuid.uuid5(UPGRADE_NAMESPACE, "product/" + VERSION))


def add(db, table, rows):
    if rows:
        msilib.add_data(db, table, rows)


def create_database(path: Path):
    db = msilib.OpenDatabase(str(path), msilib.MSIDBOPEN_CREATE)
    for table in schema.tables:
        table.create(db)
    db.Commit()
    del db
    # Codepage set before inserting any product text or French strings.
    force_codepage = BUILD_DIR / "_ForceCodepage.idt"
    force_codepage.write_bytes(b"\r\n\r\n1252\t_ForceCodepage\r\n")
    api = ctypes.WinDLL("msi.dll")
    api.MsiOpenDatabaseW.argtypes = (wintypes.LPCWSTR, ctypes.c_void_p, ctypes.POINTER(wintypes.UINT))
    api.MsiDatabaseImportW.argtypes = (wintypes.UINT, wintypes.LPCWSTR, wintypes.LPCWSTR)
    api.MsiDatabaseCommit.argtypes = (wintypes.UINT,)
    api.MsiCloseHandle.argtypes = (wintypes.UINT,)
    handle = wintypes.UINT()
    try:
        result = api.MsiOpenDatabaseW(str(path), 1, ctypes.byref(handle))  # MSIDBOPEN_TRANSACT
        if result:
            raise OSError(result, "MsiOpenDatabaseW")
        result = api.MsiDatabaseImportW(handle, str(BUILD_DIR), force_codepage.name)
        if result:
            raise OSError(result, "MsiDatabaseImportW")
        result = api.MsiDatabaseCommit(handle)
        if result:
            raise OSError(result, "MsiDatabaseCommit")
    finally:
        if handle.value:
            api.MsiCloseHandle(handle)
        force_codepage.unlink()
    db = msilib.OpenDatabase(str(path), msilib.MSIDBOPEN_TRANSACT)
    add(db, "_Validation", schema._Validation_records)

    summary = db.GetSummaryInformation(20)
    summary.SetProperty(msilib.PID_CODEPAGE, 1252)
    summary.SetProperty(msilib.PID_TITLE, "Installation de Bureau Pro")
    summary.SetProperty(msilib.PID_SUBJECT, PRODUCT)
    summary.SetProperty(msilib.PID_AUTHOR, AUTHOR)
    summary.SetProperty(msilib.PID_KEYWORDS, "Bureau, rangement, applications")
    summary.SetProperty(msilib.PID_COMMENTS, "Installation personnelle de Bureau Pro")
    # Platform-independent PowerShell payload; a 32-bit MSI works on x86 and x64.
    summary.SetProperty(msilib.PID_TEMPLATE, "Intel;1036")
    summary.SetProperty(msilib.PID_REVNUMBER, guid(uuid.uuid4()))
    summary.SetProperty(msilib.PID_WORDCOUNT, 2 | 8)  # compressed, no elevation to install
    summary.SetProperty(msilib.PID_PAGECOUNT, 500)  # Windows Installer 5.0
    summary.SetProperty(msilib.PID_APPNAME, PRODUCT)
    summary.SetProperty(msilib.PID_SECURITY, 2)  # read-only recommended
    summary.Persist()
    return db


def add_properties(db):
    add(db, "Property", [
        ("ProductName", PRODUCT),
        ("ProductCode", product_code()),
        ("UpgradeCode", guid(UPGRADE_NAMESPACE)),
        ("ProductVersion", VERSION),
        ("Manufacturer", AUTHOR),
        ("ProductLanguage", LANGUAGE),
        ("INSTALLLEVEL", "1"),
        ("ARPPRODUCTICON", "BureauProIcon.ico"),
        ("ARPNOMODIFY", "1"),
        ("ARPCOMMENTS", "Outil gratuit de rangement du Bureau Windows."),
        ("ARPURLINFOABOUT", "https://pascalchirac.github.io/PORTFOLIO/"),
        ("DefaultUIFont", "BodyFont"),
        ("SecureCustomProperties", "INSTALLFOLDER;OLDERPRODUCTS;NEWERPRODUCTS"),
    ])
    # ALLUSERS is intentionally unset: standard per-user MSI installation.
    add(db, "LaunchCondition", [
        ("NOT ALLUSERS", "Bureau Pro s'installe uniquement pour votre compte Windows."),
        ("NOT NEWERPRODUCTS OR Installed", "Une version plus récente de Bureau Pro est déjà installée."),
    ])
    add(db, "Upgrade", [
        (guid(UPGRADE_NAMESPACE), None, VERSION, None, 1, None, "OLDERPRODUCTS"),
        (guid(UPGRADE_NAMESPACE), VERSION, None, None, 2, None, "NEWERPRODUCTS"),
    ])
    # A command-line installation directory must be remembered for repair/uninstall.
    # Store it in HKCU and resolve it before the directory costing actions.
    add(db, "RegLocator", [("RememberedInstallLocation", 1, INSTALL_LOCATION_KEY, "InstallLocation", 2)])
    add(db, "AppSearch", [("INSTALLFOLDER", "RememberedInstallLocation")])


class FileHashInfo(ctypes.Structure):
    _fields_ = [("dwFileHashInfoSize", wintypes.DWORD), ("dwData", wintypes.DWORD * 4)]


def file_hash_values(path: Path):
    info = FileHashInfo()
    info.dwFileHashInfoSize = ctypes.sizeof(info)
    get_hash = ctypes.WinDLL("msi.dll").MsiGetFileHashW
    get_hash.argtypes = (wintypes.LPCWSTR, wintypes.DWORD, ctypes.POINTER(FileHashInfo))
    get_hash.restype = wintypes.UINT
    result = get_hash(str(path), 0, ctypes.byref(info))
    if result:
        raise OSError(result, f"MsiGetFileHashW failed for {path.name}")
    return tuple(ctypes.c_int32(word).value for word in info.dwData)


def add_component(db, name, directory):
    registry_id = "Registry_" + name
    add(db, "Component", [
        (name, component_guid(name), directory, 4, None, registry_id),
    ])
    add(db, "Registry", [
        (registry_id, 1, REGISTRY_KEY, name, "#1", name),
    ])
    add(db, "FeatureComponents", [("Main", name)])


def add_files_and_shortcuts(db, payload: Path):
    add(db, "Directory", [
        ("TARGETDIR", None, "SourceDir"),
        ("LocalAppDataFolder", "TARGETDIR", "."),
        ("INSTALLFOLDER", "LocalAppDataFolder", "BUREAU~1|Bureau Pro"),
        ("ProgramMenuFolder", "TARGETDIR", "."),
        ("BureauMenuFolder", "ProgramMenuFolder", "BUREAU~1|Bureau Pro"),
        ("DesktopFolder", "TARGETDIR", "."),
    ])
    add(db, "Feature", [
        ("Main", None, PRODUCT, "Rangement du Bureau et des applications", 1, 1, "INSTALLFOLDER", 16),
    ])
    cabinet = msilib.CAB("BureauPro.cab")
    for logical_name, filename, shortname in PAYLOAD_FILES:
        component = "Payload_" + logical_name
        file_id = "File_" + logical_name
        physical = source_path(payload, filename)
        add_component(db, component, "INSTALLFOLDER")
        seq, _ = cabinet.append(str(physical), filename, file_id)
        add(db, "File", [
            (file_id, component, shortname + "|" + filename, physical.stat().st_size,
             None, None, 512, seq),
        ])
        add(db, "MsiFileHash", [(file_id, 0, *file_hash_values(physical))])

    add(db, "Registry", [("Registry_InstallLocation", 1, INSTALL_LOCATION_KEY, "InstallLocation", "[INSTALLFOLDER]", "Payload_GUI")])

    add(db, "Icon", [("BureauProIcon.ico", msilib.Binary(str(payload / "BureauPro.ico")))])
    add_component(db, "StartMenuShortcut", "BureauMenuFolder")
    add_component(db, "DesktopShortcut", "DesktopFolder")
    # Non-advertised shortcuts: the application is an ordinary, local PowerShell GUI.
    target = r"[WindowsFolder]System32\WindowsPowerShell\v1.0\powershell.exe"
    arguments = '-NoProfile -STA -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "[INSTALLFOLDER]BureauPro.ps1"'
    add(db, "Shortcut", [
        ("StartMenuLaunch", "BureauMenuFolder", "BUREAU~1|Bureau Pro", "StartMenuShortcut", target,
         arguments, "Rangement du Bureau et des raccourcis", None, "BureauProIcon.ico", 0, 1, "INSTALLFOLDER"),
        ("DesktopLaunch", "DesktopFolder", "BUREAU~1|Bureau Pro", "DesktopShortcut", target,
         arguments, "Rangement du Bureau et des raccourcis", None, "BureauProIcon.ico", 0, 1, "INSTALLFOLDER"),
    ])
    # Remove only empty installation and shortcut directories. Never remove a user's sorted data.
    add(db, "RemoveFile", [
        ("RemoveEmptyInstallFolder", "Payload_GUI", None, "INSTALLFOLDER", 2),
        ("RemoveEmptyMenuFolder", "StartMenuShortcut", None, "BureauMenuFolder", 2),
    ])
    cabinet.commit(db)


def text_control(dialog, name, x, y, width, height, text):
    return (dialog, name, "Text", x, y, width, height, 3, None, text, None, None)


def button(dialog, name, x, label, next_control=None, y=178, width=76):
    return (dialog, name, "PushButton", x, y, width, 19, 3, None, label, next_control, None)


def dialog(dialog_id, first, default=None, cancel=None, attributes=3):
    return (dialog_id, 50, 50, 370, 212, attributes, "Bureau Pro - Installation", first, default, cancel)


def add_french_ui(db):
    add(db, "TextStyle", [
        ("BodyFont", "Segoe UI", 9, 0, 0),
        ("TitleFont", "Segoe UI", 19, 0x482515, 1),
        ("SmallFont", "Segoe UI", 8, 0x646464, 0),
    ])
    add(db, "Dialog", [
        dialog("WelcomeDlg", "Install", "Install", "Cancel"),
        dialog("MaintenanceDlg", "Repair", "Repair", "Cancel"),
        dialog("RemoveDlg", "Remove", "Remove", "Cancel"),
        dialog("ProgressDlg", "Cancel", None, "Cancel", attributes=1),
        dialog("ExitDialog", "Finish", "Finish", "Finish"),
        dialog("FatalError", "Finish", "Finish", "Finish"),
        dialog("UserExit", "Finish", "Finish", "Finish"),
        ("CancelDlg", 50, 50, 270, 91, 3, "Bureau Pro", "No", "No", "No"),
    ])
    controls = []
    for dlg, title, detail in (
        ("WelcomeDlg", "Bureau Pro", "Bienvenue dans Bureau Pro 1.0.0.\r\n\r\nCet assistant installe l'application pour votre compte Windows. Les fichiers, dossiers et raccourcis sont classés uniquement lorsque vous le décidez dans l'application."),
        ("MaintenanceDlg", "Gérer Bureau Pro", "Bureau Pro est déjà installé. Vous pouvez réparer les fichiers de l'application ou la désinstaller. Les documents et l'historique de vos rangements sont conservés."),
        ("RemoveDlg", "Désinstaller Bureau Pro", "L'application et ses raccourcis de lancement seront retirés. Vos fichiers classés, vos raccourcis rangés et leur historique sont conservés."),
        ("ProgressDlg", "Bureau Pro", "Veuillez patienter pendant l'opération sur Bureau Pro."),
        ("ExitDialog", "Opération terminée", "L'opération est terminée.\r\n\r\nAprès installation, Bureau Pro est accessible depuis le Bureau et le menu Démarrer."),
        ("FatalError", "Installation interrompue", "Une erreur est survenue pendant l'opération. Fermez l'assistant, puis réessayez."),
        ("UserExit", "Installation annulée", "Vous avez annulé l'opération. Fermez cet assistant."),
    ):
        controls += [
            text_control(dlg, "Title", 20, 16, 328, 30, "{\\TitleFont}" + title),
            text_control(dlg, "Detail", 20, 58, 326, 91, detail),
            text_control(dlg, "Publisher", 20, 158 if dlg == "MaintenanceDlg" else 183,
                         170, 15, "{\\SmallFont}EPEY Pascal Chirac  |  v1.0.0"),
        ]
    controls += [
        button("WelcomeDlg", "Install", 190, "Installer", "Cancel"),
        button("WelcomeDlg", "Cancel", 274, "Annuler", "Install"),
        button("MaintenanceDlg", "Repair", 103, "Réparer", "Remove"),
        button("MaintenanceDlg", "Remove", 188, "Désinstaller", "Cancel"),
        button("MaintenanceDlg", "Cancel", 274, "Annuler", "Repair"),
        button("RemoveDlg", "Remove", 188, "Désinstaller", "Cancel"),
        button("RemoveDlg", "Cancel", 274, "Annuler", "Remove"),
        ("ProgressDlg", "Progress", "ProgressBar", 20, 125, 328, 12, 65537, None, None, None, None),
        text_control("ProgressDlg", "Action", 20, 143, 328, 21, ""),
        button("ProgressDlg", "Cancel", 274, "Annuler", "Cancel"),
        button("ExitDialog", "Finish", 274, "Fermer", "Finish"),
        button("FatalError", "Finish", 274, "Fermer", "Finish"),
        button("UserExit", "Finish", 274, "Fermer", "Finish"),
        text_control("CancelDlg", "Question", 15, 15, 238, 32, "Voulez-vous vraiment annuler cette opération ?"),
        button("CancelDlg", "Yes", 96, "Oui", "No", y=57, width=70),
        button("CancelDlg", "No", 174, "Non", "Yes", y=57, width=70),
    ]
    add(db, "Control", controls)
    add(db, "ControlEvent", [
        ("WelcomeDlg", "Install", "EndDialog", "Return", "1", 1),
        ("WelcomeDlg", "Cancel", "EndDialog", "Exit", "1", 1),
        ("MaintenanceDlg", "Repair", "ReinstallMode", "omus", "1", 1),
        ("MaintenanceDlg", "Repair", "Reinstall", "ALL", "1", 2),
        ("MaintenanceDlg", "Repair", "EndDialog", "Return", "1", 3),
        ("MaintenanceDlg", "Remove", "Remove", "ALL", "1", 1),
        ("MaintenanceDlg", "Remove", "EndDialog", "Return", "1", 2),
        ("MaintenanceDlg", "Cancel", "EndDialog", "Exit", "1", 1),
        ("RemoveDlg", "Remove", "EndDialog", "Return", "1", 1),
        ("RemoveDlg", "Cancel", "EndDialog", "Exit", "1", 1),
        ("ProgressDlg", "Cancel", "SpawnDialog", "CancelDlg", "1", 1),
        ("CancelDlg", "Yes", "EndDialog", "Exit", "1", 1),
        ("CancelDlg", "No", "EndDialog", "Return", "1", 1),
        ("ExitDialog", "Finish", "EndDialog", "Return", "1", 1),
        ("FatalError", "Finish", "EndDialog", "Exit", "1", 1),
        ("UserExit", "Finish", "EndDialog", "Exit", "1", 1),
    ])
    add(db, "EventMapping", [
        ("ProgressDlg", "Progress", "SetProgress", "Progress"),
        ("ProgressDlg", "Action", "ActionText", "Text"),
    ])
    add(db, "ActionText", [
        ("InstallFiles", "Copie des fichiers de Bureau Pro", "Fichier : [1]"),
        ("CreateShortcuts", "Création des raccourcis de lancement", "[1]"),
        ("RemoveShortcuts", "Suppression des raccourcis de lancement", "[1]"),
        ("RemoveFiles", "Suppression des fichiers de l'application", "Fichier : [1]"),
        ("WriteRegistryValues", "Enregistrement de Bureau Pro", None),
        ("RegisterProduct", "Enregistrement du logiciel dans Windows", None),
        ("InstallFinalize", "Finalisation de l'opération", None),
    ])


def add_sequences(db):
    for table in sequence.tables:
        rows = list(getattr(sequence, table))
        if table == "InstallExecuteSequence":
            rows = [row for row in rows if row[0] not in ("FindRelatedProducts", "RemoveExistingProducts")]
            rows += [("FindRelatedProducts", None, 50), ("RemoveExistingProducts", "OLDERPRODUCTS", 1510)]
        elif table == "InstallUISequence":
            rows = [row for row in rows if row[0] not in ("ExitDialog", "FatalError", "UserExit", "FindRelatedProducts")]
            rows += [
                ("FindRelatedProducts", None, 50),
                ("WelcomeDlg", "NOT Installed AND UILevel = 5", 1100),
                ("MaintenanceDlg", 'Installed AND NOT REMOVE AND NOT REINSTALL AND UILevel = 5', 1110),
                ("RemoveDlg", 'Installed AND REMOVE~="ALL" AND UILevel = 5', 1120),
                ("ProgressDlg", "UILevel >= 4", 1250),
                ("ExitDialog", "UILevel = 5", -1),
                ("FatalError", "UILevel = 5", -3),
                ("UserExit", "UILevel = 5", -2),
            ]
        add(db, table, rows)


def verify_structure(path: Path):
    db = msilib.OpenDatabase(str(path), msilib.MSIDBOPEN_READONLY)
    view = db.OpenView("SELECT `File`,`FileName`,`FileSize` FROM `File` ORDER BY `Sequence`")
    view.Execute(None)
    rows = []
    while (record := view.Fetch()) is not None:
        rows.append((record.GetString(1), record.GetString(2).split("|")[-1], record.GetInteger(3)))
    view.Close()
    if [item[1] for item in rows] != [item[1] for item in PAYLOAD_FILES]:
        raise RuntimeError("Unexpected payload in MSI File table")
    view = db.OpenView("SELECT `Name` FROM `_Streams` WHERE `Name` = 'BureauPro.cab'")
    view.Execute(None)
    if view.Fetch() is None:
        raise RuntimeError("Embedded cabinet missing")
    view.Close()
    print("Verified MSI payload and embedded cabinet:")
    for _, name, size in rows:
        print(f"  {name}: {size} bytes")


def build(payload: Path, output: Path):
    for _, filename, _ in PAYLOAD_FILES:
        path = source_path(payload, filename)
        if not path.is_file() or path.stat().st_size == 0:
            raise FileNotFoundError(f"Missing or empty payload file: {filename}")
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_suffix(".building.msi")
    if temporary.exists():
        temporary.unlink()
    db = create_database(temporary)
    try:
        add_properties(db)
        add_files_and_shortcuts(db, payload)
        add_french_ui(db)
        add_sequences(db)
        db.Commit()
    finally:
        del db
    verify_structure(temporary)
    temporary.replace(output)
    print(f"Created: {output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--payload", type=Path, default=PAYLOAD_DIR)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    build(args.payload.resolve(), args.output.resolve())
