// SPDX-License-Identifier: GPL-3.0-only
// Copyright (c) 2026 EPEY Pascal Chirac
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace BureauPro.Store
{
    public sealed class SortOptions
    {
        public bool Files, Folders, Shortcuts;
    }

    [DataContract]
    public sealed class MoveEntry
    {
        [DataMember] public string Id { get; set; }
        [DataMember] public string Source { get; set; }
        [DataMember] public string Destination { get; set; }
        [DataMember] public string Category { get; set; }
        [DataMember] public bool IsDirectory { get; set; }
        [DataMember] public bool IsShortcut { get; set; }
        [DataMember] public long? Bytes { get; set; }
        [DataMember] public string WriteTicks { get; set; }
        [DataMember] public string Hash { get; set; }
        [DataMember] public string Location { get; set; }

        internal MoveEntry Copy()
        {
            return (MoveEntry)MemberwiseClone();
        }
    }

    public sealed class SkipEntry
    {
        public string Name { get; set; }
        public string Reason { get; set; }
    }

    public sealed class MovePlan
    {
        public List<MoveEntry> Moves = new List<MoveEntry>();
        public List<SkipEntry> Skipped = new List<SkipEntry>();

        public string Describe()
        {
            var output = new StringBuilder();
            output.AppendLine("APERÇU DU RANGEMENT");
            output.AppendLine(String.Format("{0} élément(s) à déplacer • {1} conservé(s)", Moves.Count, Skipped.Count));
            foreach (var group in Moves.GroupBy(entry => entry.Category).OrderBy(group => group.Key))
            {
                output.AppendLine();
                output.AppendLine(group.Key);
                foreach (var entry in group)
                {
                    string sourceName = Path.GetFileName(entry.Source);
                    string destName = Path.GetFileName(entry.Destination);
                    string label = entry.IsDirectory ? "Dossier" : entry.IsShortcut ? "Raccourci" : "Fichier";
                    output.AppendLine("  [" + label + "] " + sourceName +
                        (sourceName == destName ? "" : " → " + destName + " (doublon évité)"));
                }
            }
            if (Skipped.Count != 0)
            {
                output.AppendLine();
                output.AppendLine("ÉLÉMENTS CONSERVÉS");
                foreach (var group in Skipped.GroupBy(entry => entry.Reason).OrderBy(group => group.Key))
                {
                    output.AppendLine("  " + group.Count() + " — " + group.Key);
                    foreach (var entry in group)
                        output.AppendLine("    " + entry.Name);
                }
            }
            return output.ToString();
        }
    }

    public sealed class OperationResult
    {
        public int Moved, Failed;
        internal bool IsUndo;
        internal readonly List<string> Notes = new List<string>();

        public string Describe()
        {
            return String.Format("{0} : {1} {2}, {3} échec(s).",
                IsUndo ? "ANNULATION TERMINÉE" : "RANGEMENT TERMINÉ",
                Moved, IsUndo ? "restauré(s)" : "déplacé(s)", Failed)
                + (Notes.Count == 0 ? "" : Environment.NewLine + String.Join(Environment.NewLine, Notes));
        }
    }

    public sealed class Organizer
    {
        private const string Career = "01 - Carrière et candidatures";
        private const string Work = "02 - Travail et exploitation IT";
        private const string Training = "03 - Formations et certifications";
        private const string Projects = "04 - Projets et cybersécurité";
        private const string Technical = "05 - Informatique et fichiers techniques";
        private const string Office = "06 - Documents et bureautique";
        private const string Media = "07 - Médias";
        private const string Archives = "08 - Archives et logiciels";
        private const FileAttributes ProtectedAttributes = FileAttributes.Hidden | FileAttributes.System | FileAttributes.ReparsePoint;
        private static readonly StringComparer PathComparer = StringComparer.OrdinalIgnoreCase;
        private static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);
        private static readonly HashSet<string> DeviceNames = Names("BureauPro.ps1|BureauPro.ico|BureauPro.exe|Ranger_Bureau.ps1|Ranger_Raccourcis.ps1|Ranger mon bureau.bat|Rangement_journal.txt");
        private static readonly HashSet<string> ShortcutExtensions = Names(".lnk|.url|.website|.appref-ms");
        private static readonly HashSet<string> OtherShortcutExtensions = Names(".library-ms|.scf");
        private static readonly HashSet<string> TemporaryExtensions = Names(".tmp|.part|.partial|.crdownload|.download|.lock|.lck|.opdownload");
        private static readonly HashSet<string> SensitiveExtensions = Names(".ini|.dll|.sys|.drv|.ocx|.config|.pem|.key|.pfx|.p12|.cer|.crt|.csr|.der|.kdbx|.ppk|.ovpn|.rdp|.db|.sqlite|.sqlite3");
        private static readonly Dictionary<string, string> ExtensionCategories = BuildExtensionCategories();
        private static readonly KeyValuePair<string, string>[] ShortcutPatterns =
        {
            Rule("01 - Navigateurs et Web", "firefox(?: ?portable)?|mozilla|google ?chrome|chrome(?: ?portable)?|chromium|edge|safari|brave|opera|vivaldi|tor browser|duckduckgo|internet explorer"),
            Rule("03 - Cybersécurité et confidentialité", "antivirus|kaspersky|bitdefender|malwarebytes|defender|burp suite|zap|proton pass|proton ?vpn|nord ?vpn|express ?vpn|surfshark|open ?vpn|vpn|forti ?client|cisco secure client|sophos|symantec|crowdstrike|keepass(?:xc)?|bitwarden|1password|lastpass|nmap|nessus|veracrypt|wireshark security"),
            Rule("02 - Réseaux et infrastructure", "cisco|packet tracer|gns3|eve ng|putty|winscp|wireshark|securecrt|mremoteng|moba ?xterm|filezilla|remote desktop|bureau a distance|centreon|zabbix|prtg|splunk|vmware|virtual ?box|hyper v|docker(?: ?desktop)?|portainer|mikrotik|winbox|anydesk|teamviewer|proxmox"),
            Rule("04 - Développement, données et IA", "visual ?studio(?: ?code)?|vs ?code|vscodium|git bash|git gui|github(?: desktop)?|gitlab|dbeaver|mysql|postgresql|pgadmin|mariadb|sqlite|sql developer|sql server management studio|power bi|python|jupyter|anaconda|pycharm|intellij|eclipse|netbeans|jetbrains|postman|insomnia|anything ?llm|ollama|claude|chat ?gpt|gemini|grok|openclaw(?: companion)?|copilot|cursor|notepad|sublime text|windows terminal|powershell|wsl|node js|r studio|android studio|visual paradigm"),
            Rule("05 - Maintenance et sauvegardes", "acronis|macrium|crystal ?disk(?:info|mark)?|wiztree|tree ?size|rufus|ventoy|7 zip|winrar|3utools|hwi?nfo|hwmonitor|cpu z|gpu z|ccleaner|recuva|clonezilla|veeam|easeus|aomei|disk ?genius|hddscan|memtest|malware removal|glpi|service ?now|manage ?engine service ?desk|ocs inventory"),
            Rule("06 - Communication et collaboration", "webex|microsip|microsoft teams|teams|skype|slack|zoom|whatsapp|telegram|discord|signal|facebook|messenger|linkedin|thunderbird"),
            Rule("07 - Bureautique et carrière", "microsoft office|office|microsoft 365|word|excel|power ?point|outlook|libre ?office|open ?office|adobe acrobat|nitro(?: pdf)?|foxit|pdf|one ?drive|google drive|proton drive|drop ?box|notion|todoist|onenote|evernote|calculator|calculatrice"),
            Rule("08 - Multimédia", "vlc|capcut|itunes|deemix|flemmix|ocam|obs(?: studio)?|audacity|gimp|photoshop|premiere|davinci|spotify|foobar2000|media player|lecteur multimedia|music|musique|paint|photos|mpc hc|kdenlive|blender|handbrake|potplayer")
        };

        public string DesktopPath { get; private set; }
        public string HubPath { get; private set; }
        public string ApplicationsPath { get; private set; }
        public string HistoryPath { get; private set; }

        public Organizer(string desktopPath)
        {
            if (String.IsNullOrWhiteSpace(desktopPath) || !Path.IsPathRooted(desktopPath))
                throw new ArgumentException("Le Bureau doit être un dossier réel et accessible.");
            DesktopPath = FullPath(desktopPath);
            if (PathComparer.Equals(DesktopPath, FullPath(Path.GetPathRoot(DesktopPath))))
                throw new ArgumentException("Le Bureau ne peut pas être la racine d’un volume.");
            var common = Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory);
            if (!String.IsNullOrEmpty(common) && PathComparer.Equals(DesktopPath, FullPath(common)))
                throw new ArgumentException("Le Bureau public est hors du périmètre de cette édition.");
            HubPath = Path.Combine(DesktopPath, "Bureau - Classement");
            ApplicationsPath = Path.Combine(DesktopPath, "Applications");
            HistoryPath = Path.Combine(HubPath, "00 - Historique");
            ValidateRoot();
        }

        public MovePlan Preview(SortOptions options)
        {
            if (options == null) throw new ArgumentNullException("options");
            ValidateRoot();
            var plan = new MovePlan();
            var reserved = new HashSet<string>(PathComparer);
            foreach (var item in new DirectoryInfo(DesktopPath).EnumerateFileSystemInfos().OrderBy(item => item.Name, PathComparer))
            {
                try
                {
                    var attributes = File.GetAttributes(item.FullName);
                    bool directory = (attributes & FileAttributes.Directory) != 0;
                    bool shortcut = !directory && ShortcutExtensions.Contains(item.Extension);
                    string reason = ProtectionReason(item.Name, attributes, shortcut);
                    if (reason == null && !((directory && options.Folders) || (shortcut && options.Shortcuts) || (!directory && !shortcut && options.Files)))
                        reason = "Option de classement désactivée";
                    string category = reason == null ? Classify(item.Name, directory, shortcut) : null;
                    if (reason == null && directory && HasProjectMarker(item.FullName))
                        reason = "Projet actif à conserver";
                    if (reason == null && category == null)
                        reason = "À vérifier manuellement (type ou dossier non reconnu)";
                    if (reason != null)
                    {
                        plan.Skipped.Add(new SkipEntry { Name = item.Name, Reason = reason });
                        continue;
                    }
                    string parent = Path.Combine(shortcut ? ApplicationsPath : HubPath, category);
                    SafeDirectory(parent, false);
                    var entry = new MoveEntry
                    {
                        Id = Guid.NewGuid().ToString("N"),
                        Source = item.FullName,
                        Destination = UniqueDestination(item.Name, directory, parent, reserved),
                        Category = category,
                        IsDirectory = directory,
                        IsShortcut = shortcut,
                        Location = shortcut ? "Personnel" : null
                    };
                    if (shortcut) entry.Hash = Digest(item.FullName);
                    if (!directory) CaptureFileState(entry, item.FullName);
                    ValidatePair(entry, shortcut);
                    plan.Moves.Add(entry);
                }
                catch (Exception ex)
                {
                    if (!IsFileProblem(ex)) throw;
                    plan.Skipped.Add(new SkipEntry { Name = item.Name, Reason = "À vérifier : " + ex.Message });
                }
            }
            return plan;
        }

        public OperationResult Apply(MovePlan plan)
        {
            if (plan == null) throw new ArgumentNullException("plan");
            ValidateRoot();
            var result = new OperationResult();
            var entries = plan.Moves.Select(entry => entry.Copy()).ToList();
            foreach (bool shortcuts in new[] { false, true })
            {
                List<MoveEntry> batch = entries.Where(entry => entry.IsShortcut == shortcuts).ToList();
                if (batch.Count == 0) continue;
                using (OpenLock(shortcuts))
                {
                    string journal = Path.Combine(HistoryPath, JournalPrefix(shortcuts) +
                        DateTime.Now.ToString("yyyyMMdd_HHmmss_fff", CultureInfo.InvariantCulture) + "_" +
                        Guid.NewGuid().ToString("N") + ".jsonl");
                    using (var stream = new FileStream(journal, FileMode.CreateNew, FileAccess.Write, FileShare.Read))
                    {
                        foreach (MoveEntry entry in batch)
                        {
                            WriteEvent(stream, "Prepared", entry, "");
                            try { Move(entry, shortcuts, false); }
                            catch (Exception ex)
                            {
                                if (!IsFileProblem(ex)) throw;
                                result.Failed++;
                                WriteEvent(stream, "Failed", entry, ex.Message);
                                result.Notes.Add(Path.GetFileName(entry.Source) + " — " + ex.Message);
                                continue;
                            }
                            result.Moved++;
                            if (!entry.IsDirectory && !shortcuts)
                                CaptureFileState(entry, entry.Destination);
                            WriteEvent(stream, "Moved", entry, "");
                        }
                    }
                    result.Notes.Add("Historique : " + journal);
                }
            }
            if (entries.Count == 0) result.Notes.Add("Aucun élément à déplacer.");
            return result;
        }

        public OperationResult Undo(bool shortcuts)
        {
            ValidateRoot();
            var result = new OperationResult { IsUndo = true };
            if (!GetAttributes(HistoryPath).HasValue)
            {
                result.Notes.Add("Aucun rangement à annuler.");
                return result;
            }
            using (OpenLock(shortcuts))
            {
                UndoBatch batch = LastUndoBatch(shortcuts, result);
                if (batch == null)
                {
                    result.Notes.Add("Aucun rangement à annuler.");
                    return result;
                }
                EnsureRegularFile(batch.Journal);
                using (var stream = new FileStream(batch.Journal, FileMode.Open, FileAccess.ReadWrite, FileShare.Read))
                {
                    SeparateLastLine(stream);
                    for (int i = batch.Entries.Count - 1; i >= 0; i--)
                    {
                        MoveEntry entry = batch.Entries[i];
                        try
                        {
                            ValidatePair(entry, shortcuts);
                            // An interrupted restoration may already have returned this item.
                            if (!GetAttributes(entry.Destination).HasValue && GetAttributes(entry.Source).HasValue)
                            {
                                VerifyExpected(entry, entry.Source);
                                result.Notes.Add(Path.GetFileName(entry.Source) + " — déjà restauré.");
                            }
                            else
                            {
                                Move(entry, shortcuts, true);
                                result.Moved++;
                            }
                        }
                        catch (Exception ex)
                        {
                            if (!IsFileProblem(ex)) throw;
                            result.Failed++;
                            WriteEvent(stream, "UndoBlocked", entry, ex.Message);
                            result.Notes.Add(Path.GetFileName(entry.Source) + " — " + ex.Message);
                            continue;
                        }
                        WriteEvent(stream, "Undone", entry, "");
                    }
                }
                result.Notes.Add("Historique : " + batch.Journal);
            }
            return result;
        }

        private static HashSet<string> Names(string values)
        {
            return new HashSet<string>(values.Split('|'), PathComparer);
        }

        private static KeyValuePair<string, string> Rule(string category, string pattern)
        {
            return new KeyValuePair<string, string>(category, pattern);
        }

        private static Dictionary<string, string> BuildExtensionCategories()
        {
            var values = new Dictionary<string, string>(PathComparer);
            var rules = new[]
            {
                Rule(Office + "\\Documents généraux", ".doc|.docx|.docm|.odt|.pdf|.rtf|.xps"),
                Rule(Office + "\\Tableurs", ".xls|.xlsx|.xlsm|.csv|.ods|.tsv"),
                Rule(Office + "\\Présentations", ".ppt|.pptx|.pptm|.odp|.pps|.ppsx"),
                Rule(Office + "\\Notes", ".txt|.md|.rst|.one"),
                Rule(Media + "\\Images et captures", ".jpg|.jpeg|.png|.gif|.bmp|.webp|.svg|.heic|.tif|.tiff|.ico"),
                Rule(Media + "\\Vidéos", ".mp4|.mkv|.mov|.avi|.webm|.wmv|.m4v"),
                Rule(Media + "\\Audio", ".mp3|.wav|.m4a|.flac|.ogg|.aac"),
                Rule(Archives + "\\Archives et images disque", ".zip|.rar|.7z|.iso|.img|.gz|.tar|.bz2|.xz|.vhd|.vhdx"),
                Rule(Archives + "\\Installateurs", ".exe|.msi|.msix|.appx|.appxbundle|.msixbundle|.apk"),
                Rule(Technical + "\\Scripts et code", ".bat|.cmd|.vbs|.ps1|.psm1|.py|.sh|.sql|.js|.ts|.cs|.java|.php|.ipynb"),
                Rule(Technical + "\\Web et données", ".html|.htm|.css|.json|.xml|.yaml|.yml|.toml"),
                Rule(Technical + "\\Journaux et diagnostics", ".log|.evtx|.pcap|.pcapng|.etl|.dmp"),
                Rule(Technical + "\\Réseaux et schémas", ".pkt|.pka|.drawio|.vsd|.vsdx|.gns3")
            };
            foreach (var rule in rules)
                foreach (string ext in rule.Value.Split('|'))
                    values.Add(ext, rule.Key);
            return values;
        }

        private static string Normalized(string name)
        {
            return Regex.Replace(name.Normalize(NormalizationForm.FormD), @"\p{Mn}", "").ToLowerInvariant();
        }

        private static string ShortcutName(string name)
        {
            return Regex.Replace(Regex.Replace(Normalized(Path.GetFileNameWithoutExtension(name)), @"[^\p{L}\p{Nd}]", " ").Trim(), @"\s+", " ");
        }

        private static string ProtectionReason(string fileName, FileAttributes attributes, bool shortcut)
        {
            if (DeviceNames.Contains(fileName) || PathComparer.Equals(fileName, "Bureau - Classement") ||
                PathComparer.Equals(fileName, "Applications"))
                return "Dispositif de rangement";
            if ((attributes & ProtectedAttributes) != 0)
                return "Élément système, caché ou redirigé";
            string name = Normalized(fileName);
            string ext = Path.GetExtension(fileName);
            if (Regex.IsMatch(name, @"^(~|\.env(?:\.|$)|\.git$|\.ssh$|\.gnupg$|(?:backup|sauvegarde|restauration|restore)(?:[\s_.-]|$)|certificat serveur ssl$)"))
                return "Temporaire, sensible ou sauvegarde technique";
            if ((attributes & FileAttributes.Directory) != 0)
                return null;
            if (shortcut)
            {
                string label = ShortcutName(fileName);
                if (Regex.IsMatch(label, @"^ranger (?:mon |le )?(?:bureau|raccourcis)\b") ||
                    Regex.IsMatch(label, @"^(?:bureau ?pro|ce pc|this pc|ordinateur|mon ordinateur|my computer|computer|corbeille|recycle bin|reseau|network|panneau de configuration|control panel|parametres|settings|explorateur de fichiers|file explorer|windows explorer|bureau|desktop|applications|applications communes|bureau classement)(?: raccourci| shortcut| \d+)*$"))
                    return "Raccourci système ou dispositif de rangement";
                return null;
            }
            if (ShortcutExtensions.Contains(ext) || OtherShortcutExtensions.Contains(ext))
                return "Raccourci protégé";
            if (TemporaryExtensions.Contains(ext))
                return "Fichier temporaire ou téléchargement en cours";
            if (SensitiveExtensions.Contains(ext))
                return "Fichier système, de configuration ou sensible";
            if (Regex.IsMatch(name, @"^(index\.html?$|google[0-9a-f]+\.html$|id_(rsa|ed25519)(\.pub)?$|hosts$|(?:credentials|secrets|token|private[_-]?key)(?:[._ -]|$))"))
                return "Fichier potentiellement lié à un service actif ou sensible";
            if (PathComparer.Equals(ext, ".exe") && !Regex.IsMatch(name, "setup|installer|installateur|installation"))
                return "Application exécutable potentiellement utilisée";
            return null;
        }

        private static string Classify(string fileName, bool directory, bool shortcut)
        {
            if (shortcut)
            {
                string shortcutName = ShortcutName(fileName);
                foreach (var rule in ShortcutPatterns)
                    if (Regex.IsMatch(shortcutName, "(?:^| )(?:" + rule.Value + ")(?:$| )"))
                        return rule.Key;
                return "09 - Autres raccourcis";
            }
            string name = Normalized(fileName);
            if (directory)
            {
                switch (name)
                {
                    case "archives et iso": return Archives + "\\Dossiers existants";
                    case "documents":
                    case "tableurs":
                    case "notes txt": return Office + "\\Dossiers existants";
                    case "images": return Media + "\\Dossiers existants";
                    case "scripts": return Technical + "\\Dossiers existants";
                }
            }
            if (Regex.IsMatch(name, @"^(cv(?:[\s_.-]|$)|curriculum|lettre[\s_-]+(?:de[\s_-]+)?motivation|lm[\s_-]|candidature|offre[\s_-]+(?:d[\s_-]+)?emploi)"))
                return Career + "\\CV, lettres et dossiers";
            if (Regex.IsMatch(name, @"(^|[\s_.-])(certificats?|certifications?|attestations?|diplomes?|comptia|ccna|security[+])([\s_.+-]|$)|^(?:tutos?|tutoriels?|cours|formations?|examens?)(?:[\s_.-]|$)"))
                return Training + "\\Cours, attestations et certifications";
            if (Regex.IsMatch(name, @"(^|[\s_.-])(audits?|infogerance|projets?|lab|laboratoire|soutenance)(?:[\s_.-]|$)"))
                return Projects + "\\Projets, audits et laboratoires";
            if (Regex.IsMatch(name, @"^(rapports?|rapp|memos?|checklist|re[\s_-]+incidents?|incidents?|pca|cr|missions?|compte[\s_-]+rendu|procedure|suivi)(?:[\s_.-]|$)"))
                return Work + "\\Rapports, missions et suivi";
            string category;
            return !directory && ExtensionCategories.TryGetValue(Path.GetExtension(fileName), out category) ? category : null;
        }

        private static bool HasProjectMarker(string path)
        {
            return new[] { ".git", ".venv", "node_modules" }.Any(marker => GetAttributes(Path.Combine(path, marker)).HasValue);
        }

        private static string FullPath(string path)
        {
            return Path.GetFullPath(path).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        }

        private static FileAttributes? GetAttributes(string path)
        {
            try { return File.GetAttributes(path); }
            catch (FileNotFoundException) { return null; }
            catch (DirectoryNotFoundException) { return null; }
        }

        private static bool IsChild(string root, string path)
        {
            return path.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase);
        }

        private static bool IsFileProblem(Exception ex)
        {
            return ex is IOException || ex is UnauthorizedAccessException || ex is ArgumentException ||
                ex is NotSupportedException || ex is System.Security.SecurityException || ex is CryptographicException;
        }

        private static void CheckDirectory(string path, FileAttributes? attributes)
        {
            if (attributes.HasValue && ((attributes.Value & FileAttributes.Directory) == 0 ||
                (attributes.Value & FileAttributes.ReparsePoint) != 0))
                throw new IOException("Dossier ou lien de redirection invalide : " + path);
        }

        private void ValidateRoot()
        {
            var attributes = GetAttributes(DesktopPath);
            if (!attributes.HasValue) throw new DirectoryNotFoundException("Le Bureau est inaccessible.");
            CheckDirectory(DesktopPath, attributes);
            var parent = Directory.GetParent(DesktopPath);
            while (parent != null)
            {
                CheckDirectory(parent.FullName, GetAttributes(parent.FullName));
                parent = parent.Parent;
            }
        }

        private void SafeDirectory(string path, bool create)
        {
            string full = FullPath(path);
            if (!PathComparer.Equals(full, DesktopPath) && !IsChild(DesktopPath, full))
                throw new IOException("Chemin hors du Bureau : " + full);
            ValidateRoot();
            var parents = new Stack<string>();
            for (string current = full; !PathComparer.Equals(current, DesktopPath); current = Path.GetDirectoryName(current))
                parents.Push(current);
            while (parents.Count != 0)
            {
                string current = parents.Pop();
                var attributes = GetAttributes(current);
                CheckDirectory(current, attributes);
                if (create && !attributes.HasValue)
                {
                    Directory.CreateDirectory(current);
                    CheckDirectory(current, File.GetAttributes(current));
                }
            }
        }

        private static string UniqueDestination(string name, bool directory, string parent, HashSet<string> reserved)
        {
            string candidate = Path.Combine(parent, name);
            string stem = directory ? name : Path.GetFileNameWithoutExtension(name);
            string ext = directory ? "" : Path.GetExtension(name);
            int number = 2;
            while (GetAttributes(candidate).HasValue || reserved.Contains(candidate))
                candidate = Path.Combine(parent, stem + " (" + number++.ToString(CultureInfo.InvariantCulture) + ")" + ext);
            reserved.Add(candidate);
            return candidate;
        }

        private void ValidatePair(MoveEntry entry, bool shortcuts)
        {
            string source = FullPath(entry.Source);
            string dest = FullPath(entry.Destination);
            if (!PathComparer.Equals(source, entry.Source) || !PathComparer.Equals(dest, entry.Destination) ||
                !PathComparer.Equals(Path.GetDirectoryName(source), DesktopPath))
                throw new IOException("Source ou destination invalide.");
            string name = Path.GetFileName(source);
            string ext = Path.GetExtension(name);
            if (shortcuts && (entry.IsDirectory || !ShortcutExtensions.Contains(ext) ||
                !ShortcutExtensions.Contains(Path.GetExtension(dest)) || entry.Location != "Personnel"))
                throw new IOException("Raccourci hors du Bureau personnel.");
            if (ProtectionReason(name, entry.IsDirectory ? FileAttributes.Directory : FileAttributes.Normal, shortcuts) != null)
                throw new IOException("Élément protégé.");
            string category = Classify(name, entry.IsDirectory, shortcuts);
            if (category == null || !PathComparer.Equals(entry.Category, category))
                throw new IOException("Catégorie invalide.");
            string parent = Path.Combine(shortcuts ? ApplicationsPath : HubPath, category);
            if (!PathComparer.Equals(Path.GetDirectoryName(dest), parent))
                throw new IOException("Destination de classement invalide.");
            string stem = entry.IsDirectory ? name : Path.GetFileNameWithoutExtension(name);
            string suffix = entry.IsDirectory ? "" : ext;
            if (!PathComparer.Equals(Path.GetFileName(dest), name) &&
                !Regex.IsMatch(Path.GetFileName(dest), "^" + Regex.Escape(stem) + @" \((?:[2-9]|[1-9][0-9]+)\)" + Regex.Escape(suffix) + "$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
                throw new IOException("Le nom de destination ne correspond pas à la source.");
            SafeDirectory(parent, false);
        }

        private static string Digest(string path)
        {
            using (var sha = SHA256.Create())
            using (var stream = File.OpenRead(path))
                return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "");
        }

        private static void CaptureFileState(MoveEntry entry, string path)
        {
            var file = new FileInfo(path);
            entry.Bytes = file.Length;
            entry.WriteTicks = file.LastWriteTimeUtc.Ticks.ToString(CultureInfo.InvariantCulture);
        }

        private static void VerifyExpected(MoveEntry entry, string path)
        {
            var attributes = File.GetAttributes(path);
            if ((attributes & ProtectedAttributes) != 0 || ((attributes & FileAttributes.Directory) != 0) != entry.IsDirectory)
                throw new IOException("Élément modifié, protégé ou redirigé.");
            if (entry.IsShortcut)
            {
                if (!PathComparer.Equals(entry.Hash, Digest(path)))
                    throw new IOException("Le raccourci a été modifié.");
            }
            else if (!entry.IsDirectory)
            {
                var file = new FileInfo(path);
                if (entry.Bytes != file.Length || entry.WriteTicks != file.LastWriteTimeUtc.Ticks.ToString(CultureInfo.InvariantCulture))
                    throw new IOException("Le fichier a été modifié depuis son aperçu ou son rangement.");
            }
        }

        private void Move(MoveEntry entry, bool shortcut, bool undo)
        {
            ValidatePair(entry, shortcut);
            string from = undo ? entry.Destination : entry.Source;
            string to = undo ? entry.Source : entry.Destination;
            VerifyExpected(entry, from);
            if (!undo && entry.IsDirectory && HasProjectMarker(from))
                throw new IOException("Le dossier est devenu un projet actif.");
            if (GetAttributes(to).HasValue)
                throw new IOException("Un élément existe déjà à la destination : " + to);
            SafeDirectory(Path.GetDirectoryName(to), true);
            SafeDirectory(Path.GetDirectoryName(from), false);
            VerifyExpected(entry, from);
            if (entry.IsDirectory) Directory.Move(from, to);
            else File.Move(from, to);
        }

        private static string JournalPrefix(bool shortcuts)
        {
            return shortcuts ? "Raccourcis_" : "Rangement_";
        }

        private static void EnsureRegularFile(string path)
        {
            var attributes = GetAttributes(path);
            if (attributes.HasValue && (attributes.Value & (FileAttributes.Directory | FileAttributes.ReparsePoint)) != 0)
                throw new IOException("Fichier d’historique ou verrou invalide : " + path);
        }

        private FileStream OpenLock(bool shortcuts)
        {
            SafeDirectory(HistoryPath, true);
            string lockPath = Path.Combine(HistoryPath, shortcuts ? "verrou-raccourcis.lock" : "verrou.lock");
            EnsureRegularFile(lockPath);
            try { return new FileStream(lockPath, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None); }
            catch (IOException ex) { throw new IOException("Le classement est déjà en cours. Réessayez après sa fin.", ex); }
        }

        [DataContract]
        private sealed class JournalEvent
        {
            [DataMember] public string Time;
            [DataMember] public string Action;
            [DataMember] public string Id;
            [DataMember] public MoveEntry Entry;
            [DataMember] public string Message;
        }

        private static void WriteEvent(FileStream stream, string action, MoveEntry entry, string message)
        {
            var serializer = new DataContractJsonSerializer(typeof(JournalEvent));
            using (var buffer = new MemoryStream())
            {
                serializer.WriteObject(buffer, new JournalEvent
                {
                    Time = DateTimeOffset.Now.ToString("o", CultureInfo.InvariantCulture),
                    Action = action,
                    Id = entry.Id,
                    Entry = entry,
                    Message = message
                });
                byte[] bytes = buffer.ToArray();
                stream.Write(bytes, 0, bytes.Length);
                stream.WriteByte(10);
                stream.Flush(true);
            }
        }

        private static void SeparateLastLine(FileStream stream)
        {
            if (stream.Length == 0) return;
            stream.Seek(-1, SeekOrigin.End);
            if (stream.ReadByte() != 10)
                stream.WriteByte(10);
        }

        private sealed class UndoBatch
        {
            public string Journal;
            public List<MoveEntry> Entries;
        }

        private UndoBatch LastUndoBatch(bool shortcuts, OperationResult result)
        {
            SafeDirectory(HistoryPath, false);
            foreach (string journal in Directory.EnumerateFiles(HistoryPath, JournalPrefix(shortcuts) + "*.jsonl")
                .OrderByDescending(path => Path.GetFileName(path), PathComparer))
            {
                try { EnsureRegularFile(journal); }
                catch (IOException) { continue; }
                var orderedIds = new List<string>();
                var states = new Dictionary<string, JournalEvent>(StringComparer.OrdinalIgnoreCase);
                var serializer = new DataContractJsonSerializer(typeof(JournalEvent));
                foreach (string line in File.ReadLines(journal, Utf8))
                {
                    if (String.IsNullOrWhiteSpace(line)) continue;
                    JournalEvent record;
                    try
                    {
                        using (var buffer = new MemoryStream(Utf8.GetBytes(line)))
                            record = (JournalEvent)serializer.ReadObject(buffer);
                    }
                    catch (SerializationException)
                    {
                        result.Notes.Add("Entrée illisible dans " + Path.GetFileName(journal));
                        continue;
                    }
                    if (record == null || String.IsNullOrEmpty(record.Id) || record.Entry == null ||
                        !String.Equals(record.Id, record.Entry.Id, StringComparison.OrdinalIgnoreCase))
                        continue;
                    if (record.Action == "Prepared")
                    {
                        if (!states.ContainsKey(record.Id)) orderedIds.Add(record.Id);
                        states[record.Id] = record;
                    }
                    else if (states.ContainsKey(record.Id) &&
                        (record.Action == "Moved" || record.Action == "Failed" || record.Action == "Undone"))
                        states[record.Id] = record;
                }
                var remaining = new List<MoveEntry>();
                foreach (string id in orderedIds)
                {
                    JournalEvent record = states[id];
                    MoveEntry entry = record.Entry;
                    if (shortcuts && entry.Location != "Personnel") continue;
                    entry.IsShortcut = shortcuts;
                    if (record.Action == "Moved")
                        remaining.Add(entry);
                    else if (record.Action == "Prepared")
                    {
                        try
                        {
                            ValidatePair(entry, shortcuts);
                            if (!GetAttributes(entry.Source).HasValue && GetAttributes(entry.Destination).HasValue)
                            {
                                VerifyExpected(entry, entry.Destination);
                                remaining.Add(entry);
                            }
                        }
                        catch (Exception ex)
                        {
                            if (!IsFileProblem(ex)) throw;
                            result.Notes.Add("Vérification manuelle : " + entry.Source + " — " + ex.Message);
                        }
                    }
                }
                if (remaining.Count != 0) return new UndoBatch { Journal = journal, Entries = remaining };
            }
            return null;
        }
    }
}
