// SPDX-License-Identifier: GPL-3.0-only
// Copyright (c) 2026 EPEY Pascal Chirac
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace BureauPro.Store
{
    internal static class Program
    {
        [STAThread]
        private static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            try
            {
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                Application.Run(new MainForm(desktop));
            }
            catch (Exception error)
            {
                MessageBox.Show("Bureau Pro n’a pas pu démarrer.\n\n" + error.Message,
                    "Bureau Pro", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }

    public sealed class MainForm : Form
    {
        private static readonly Color Ink = Color.FromArgb(20, 36, 43);
        private static readonly Color Accent = Color.FromArgb(196, 243, 78);
        private static readonly Color Paper = Color.FromArgb(242, 245, 243);
        private static readonly Color Muted = Color.FromArgb(75, 94, 96);
        private static readonly Color Border = Color.FromArgb(215, 224, 219);
        private readonly Organizer organizer;
        private MovePlan currentPlan;
        private bool busy;
        private ProgressBar progress;

        internal Button PreviewButton, ApplyButton, UndoFilesButton, UndoShortcutsButton;
        internal CheckBox FilesChoice, FoldersChoice, ShortcutsChoice;
        internal TextBox ResultsText;
        internal Label StatusLabel;

        public MainForm(string desktopPath)
        {
            organizer = new Organizer(desktopPath);
            Text = "Bureau Pro — Ranger mon bureau";
            Font = new Font("Segoe UI", 10F);
            BackColor = Paper;
            Size = new Size(1088, 710);
            MinimumSize = new Size(850, 600);
            StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.Dpi;

            string iconPath = AssetPath("BureauPro.ico");
            if (File.Exists(iconPath)) Icon = new Icon(iconPath);
            BuildLayout();
            FormClosing += delegate(object sender, FormClosingEventArgs args)
            {
                if (!busy) return;
                args.Cancel = true;
                MessageBox.Show(this, "L’opération est en cours. Veuillez patienter avant de fermer Bureau Pro.",
                    "Bureau Pro", MessageBoxButtons.OK, MessageBoxIcon.Information);
            };
        }

        private static string AssetPath(string name)
        {
            return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Assets", name);
        }

        private void BuildLayout()
        {
            TableLayoutPanel frame = new TableLayoutPanel
            {
                Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 3,
                BackColor = Paper, Margin = Padding.Empty, Padding = Padding.Empty
            };
            frame.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
            frame.RowStyles.Add(new RowStyle(SizeType.Absolute, 101F));
            frame.RowStyles.Add(new RowStyle(SizeType.Percent, 100F));
            frame.RowStyles.Add(new RowStyle(SizeType.Absolute, 37F));
            Controls.Add(frame);
            frame.Controls.Add(BuildHeader(), 0, 0);
            frame.Controls.Add(BuildBody(), 0, 1);
            frame.Controls.Add(BuildStatus(), 0, 2);
        }

        private Control BuildHeader()
        {
            TableLayoutPanel header = new TableLayoutPanel
            {
                ColumnCount = 3, RowCount = 1, Dock = DockStyle.Fill,
                BackColor = Ink, Padding = new Padding(20, 12, 20, 12), Margin = Padding.Empty
            };
            header.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 80F));
            header.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
            header.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 186F));
            PictureBox logo = new PictureBox
            {
                Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom,
                Margin = new Padding(0, 0, 12, 0), BackColor = Ink
            };
            string logoPath = AssetPath("BureauPro.png");
            if (File.Exists(logoPath)) logo.Image = Image.FromFile(logoPath);
            header.Controls.Add(logo, 0, 0);

            TableLayoutPanel identity = new TableLayoutPanel
            {
                Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 2, Margin = Padding.Empty
            };
            identity.RowStyles.Add(new RowStyle(SizeType.Percent, 62F));
            identity.RowStyles.Add(new RowStyle(SizeType.Percent, 38F));
            identity.Controls.Add(new Label
            {
                Text = "Bureau Pro", ForeColor = Color.White, Font = new Font("Segoe UI", 25F, FontStyle.Bold),
                Margin = Padding.Empty, Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleLeft
            }, 0, 0);
            identity.Controls.Add(new Label
            {
                Text = "Édition Microsoft Store  •  Bureau personnel", ForeColor = Accent,
                Dock = DockStyle.Fill, Margin = Padding.Empty, TextAlign = ContentAlignment.TopLeft,
                Font = new Font("Segoe UI", 10F)
            }, 0, 1);
            header.Controls.Add(identity, 1, 0);

            Version version = typeof(MainForm).Assembly.GetName().Version;
            string versionText = version.Major == 0 ? "1.0.0" : version.ToString(3);
            header.Controls.Add(new Label
            {
                Text = "GRATUIT  •  GPL v3\nVersion " + versionText,
                Font = new Font("Segoe UI", 10F), ForeColor = Color.White,
                TextAlign = ContentAlignment.MiddleRight, Dock = DockStyle.Fill
            }, 2, 0);
            return header;
        }

        private Control BuildBody()
        {
            TableLayoutPanel body = new TableLayoutPanel
            {
                ColumnCount = 2, RowCount = 1, Dock = DockStyle.Fill,
                Padding = new Padding(16, 14, 16, 14), Margin = Padding.Empty,
                BackColor = Paper
            };
            body.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 308F));
            body.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100F));
            body.Controls.Add(BuildNavigation(), 0, 0);
            body.Controls.Add(BuildResults(), 1, 0);
            return body;
        }

        private Control BuildNavigation()
        {
            FlowLayoutPanel navigation = new FlowLayoutPanel
            {
                FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoScroll = true,
                Padding = new Padding(13, 10, 13, 8), Margin = new Padding(0, 0, 10, 0),
                Dock = DockStyle.Fill, BackColor = Color.White
            };
            navigation.Controls.Add(SectionTitle("ÉLÉMENTS À CLASSER"));
            FilesChoice = Choice("Fichiers", true);
            FoldersChoice = Choice("Dossiers reconnus", true);
            ShortcutsChoice = Choice("Raccourcis d’applications", true);
            foreach (CheckBox choice in new[] { FilesChoice, FoldersChoice, ShortcutsChoice })
            {
                choice.CheckedChanged += delegate { InvalidatePreview(); };
                navigation.Controls.Add(choice);
            }
            PreviewButton = ActionButton("Analyser le bureau", false);
            PreviewButton.Click += async delegate { await PreviewAsync(); };
            navigation.Controls.Add(PreviewButton);
            ApplyButton = ActionButton("Confirmer le rangement", true);
            ApplyButton.Enabled = false;
            ApplyButton.Click += async delegate
            {
                if (currentPlan == null || currentPlan.Moves.Count == 0) return;
                DialogResult confirmation = MessageBox.Show(this,
                    "Déplacer les " + currentPlan.Moves.Count + " éléments de l’aperçu ?\n\nVous pourrez annuler les déplacements à l’aide de l’historique.",
                    "Confirmer le rangement", MessageBoxButtons.YesNo, MessageBoxIcon.Question,
                    MessageBoxDefaultButton.Button2);
                if (confirmation == DialogResult.Yes) await ApplyAsync();
            };
            navigation.Controls.Add(ApplyButton);

            navigation.Controls.Add(SectionTitle("RESTAURATION"));
            UndoFilesButton = ActionButton("Annuler le dernier rangement", false);
            UndoFilesButton.Click += async delegate { await ConfirmUndoAsync(false); };
            navigation.Controls.Add(UndoFilesButton);
            UndoShortcutsButton = ActionButton("Restaurer les raccourcis", false);
            UndoShortcutsButton.Click += async delegate { await ConfirmUndoAsync(true); };
            navigation.Controls.Add(UndoShortcutsButton);

            navigation.Controls.Add(SectionTitle("ACCÈS RAPIDES"));
            navigation.Controls.Add(Link("Ouvrir le dossier de classement", delegate { OpenFolder(organizer.HubPath); }));
            navigation.Controls.Add(Link("Ouvrir les applications classées", delegate { OpenFolder(organizer.ApplicationsPath); }));
            navigation.Controls.Add(Link("Ouvrir l’historique local", delegate { OpenFolder(organizer.HistoryPath); }));

            navigation.Controls.Add(SectionTitle("À PROPOS"));
            navigation.Controls.Add(Link("EPEY Pascal Chirac · Portfolio", delegate
            {
                OpenWithShell("https://pascalchirac.github.io/PORTFOLIO/");
            }));
            navigation.Controls.Add(Link("Licence GPL v3", delegate
            {
                string licence = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "LICENSE.txt");
                if (File.Exists(licence)) OpenWithShell(licence);
                else OpenWithShell("https://github.com/pascalchirac/Bureau-Pro/blob/main/LICENSE");
            }));
            return navigation;
        }

        private Control BuildResults()
        {
            TableLayoutPanel results = new TableLayoutPanel
            {
                RowCount = 4, ColumnCount = 1, Dock = DockStyle.Fill,
                BackColor = Color.White, Padding = new Padding(18, 13, 18, 14), Margin = Padding.Empty
            };
            results.RowStyles.Add(new RowStyle(SizeType.Absolute, 35F));
            results.RowStyles.Add(new RowStyle(SizeType.Absolute, 56F));
            results.RowStyles.Add(new RowStyle(SizeType.Percent, 100F));
            results.RowStyles.Add(new RowStyle(SizeType.Absolute, 14F));
            results.Controls.Add(new Label
            {
                Text = "Aperçu et résultats", Font = new Font("Segoe UI", 17F, FontStyle.Bold),
                ForeColor = Ink, Dock = DockStyle.Fill, Margin = Padding.Empty
            }, 0, 0);
            results.Controls.Add(new Label
            {
                Text = "Analysez les éléments de votre bureau avant de confirmer leur rangement. L’historique local permet de restaurer les déplacements.",
                Font = new Font("Segoe UI", 10F), ForeColor = Muted,
                Dock = DockStyle.Fill, Margin = new Padding(0, 4, 0, 0)
            }, 0, 1);
            ResultsText = new TextBox
            {
                Name = "ResultsText", AccessibleName = "Aperçu et résultats du rangement",
                Multiline = true, ReadOnly = true, WordWrap = true,
                ScrollBars = ScrollBars.Vertical, BackColor = Paper, ForeColor = Ink,
                BorderStyle = BorderStyle.FixedSingle, Font = new Font("Consolas", 10F),
                Dock = DockStyle.Fill, Margin = new Padding(0, 0, 0, 8)
            };
            ResultsText.Text = "BIENVENUE DANS BUREAU PRO\r\n\r\n" +
                "Bureau : " + organizer.DesktopPath + "\r\n\r\n" +
                "1. Sélectionnez ce que vous souhaitez classer.\r\n" +
                "2. Lancez une analyse pour afficher les déplacements prévus.\r\n" +
                "3. Confirmez le rangement si l’aperçu vous convient.\r\n\r\n" +
                "Le rangement concerne votre bureau personnel. Vous restez libre\r\n" +
                "de sélectionner les catégories et de restaurer les éléments\r\n" +
                "déplacés à partir de l’historique local.";
            results.Controls.Add(ResultsText, 0, 2);
            progress = new ProgressBar
            {
                Dock = DockStyle.Fill, Margin = Padding.Empty,
                Style = ProgressBarStyle.Blocks, MarqueeAnimationSpeed = 0
            };
            results.Controls.Add(progress, 0, 3);
            return results;
        }

        private Control BuildStatus()
        {
            Panel footer = new Panel
            {
                BackColor = Ink, Dock = DockStyle.Fill, Margin = Padding.Empty,
                Padding = new Padding(18, 0, 18, 0)
            };
            StatusLabel = new Label
            {
                Name = "StatusLabel", Text = "Prêt  •  Aucun fichier déplacé",
                TextAlign = ContentAlignment.MiddleLeft,
                ForeColor = Color.White, Font = new Font("Segoe UI", 9F), Dock = DockStyle.Fill
            };
            footer.Controls.Add(StatusLabel);
            return footer;
        }

        private static Label SectionTitle(string title)
        {
            return new Label
            {
                Text = title, ForeColor = Muted, Font = new Font("Segoe UI", 9F, FontStyle.Bold),
                Size = new Size(250, 26), Margin = new Padding(0, 7, 0, 2), TextAlign = ContentAlignment.MiddleLeft
            };
        }

        private static CheckBox Choice(string text, bool selected)
        {
            return new CheckBox
            {
                Text = text, Checked = selected, AutoSize = false, Size = new Size(250, 26),
                Margin = new Padding(0, 0, 0, 0), ForeColor = Ink, UseVisualStyleBackColor = true
            };
        }

        private static Button ActionButton(string text, bool primary)
        {
            Button button = new Button
            {
                Text = text, FlatStyle = FlatStyle.Flat, ForeColor = Ink,
                BackColor = primary ? Accent : Paper, Font = new Font("Segoe UI", 9.5F, FontStyle.Bold),
                Size = new Size(250, 37), Margin = new Padding(0, 4, 0, 1), Cursor = Cursors.Hand
            };
            button.FlatAppearance.BorderColor = primary ? Accent : Border;
            return button;
        }

        private static LinkLabel Link(string text, Action action)
        {
            LinkLabel link = new LinkLabel
            {
                Text = text, LinkColor = Ink, ActiveLinkColor = Muted, VisitedLinkColor = Ink,
                LinkBehavior = LinkBehavior.HoverUnderline, AutoSize = false, Size = new Size(250, 24),
                Margin = Padding.Empty, TextAlign = ContentAlignment.MiddleLeft, Font = new Font("Segoe UI", 9F)
            };
            link.LinkClicked += delegate { action(); };
            return link;
        }

        private void InvalidatePreview()
        {
            currentPlan = null;
            ApplyButton.Enabled = false;
            PreviewButton.Enabled = FilesChoice.Checked || FoldersChoice.Checked || ShortcutsChoice.Checked;
            StatusLabel.Text = "Sélection modifiée  •  Relancez l’analyse";
        }

        private void SetBusy(bool value)
        {
            busy = value;
            FilesChoice.Enabled = FoldersChoice.Enabled = ShortcutsChoice.Enabled = !value;
            UndoFilesButton.Enabled = UndoShortcutsButton.Enabled = !value;
            PreviewButton.Enabled = !value && (FilesChoice.Checked || FoldersChoice.Checked || ShortcutsChoice.Checked);
            ApplyButton.Enabled = !value && currentPlan != null && currentPlan.Moves.Count > 0;
            progress.Style = value ? ProgressBarStyle.Marquee : ProgressBarStyle.Blocks;
            progress.MarqueeAnimationSpeed = value ? 25 : 0;
            Cursor = value ? Cursors.WaitCursor : Cursors.Default;
        }

        internal async Task PreviewAsync()
        {
            if (busy || (!FilesChoice.Checked && !FoldersChoice.Checked && !ShortcutsChoice.Checked)) return;
            SortOptions options = new SortOptions
            {
                Files = FilesChoice.Checked, Folders = FoldersChoice.Checked, Shortcuts = ShortcutsChoice.Checked
            };
            currentPlan = null;
            SetBusy(true);
            StatusLabel.Text = "Analyse du bureau en cours…";
            try
            {
                currentPlan = await Task.Run(delegate { return organizer.Preview(options); });
                ShowResults(currentPlan.Describe());
                StatusLabel.Text = currentPlan.Moves.Count + " déplacement(s) prévu(s)  •  " +
                    currentPlan.Skipped.Count + " élément(s) ignoré(s)  •  Aucun fichier déplacé";
            }
            catch (Exception error)
            {
                ShowError("Analyse impossible", error);
            }
            finally { SetBusy(false); }
        }

        internal async Task ApplyAsync()
        {
            if (busy || currentPlan == null || currentPlan.Moves.Count == 0) return;
            MovePlan plan = currentPlan;
            currentPlan = null;
            SetBusy(true);
            StatusLabel.Text = "Rangement en cours…";
            try
            {
                OperationResult result = await Task.Run(delegate { return organizer.Apply(plan); });
                ShowResults(result.Describe());
                StatusLabel.Text = result.Moved + " élément(s) déplacé(s)  •  " + result.Failed + " échec(s)";
            }
            catch (Exception error) { ShowError("Rangement interrompu", error); }
            finally { SetBusy(false); }
        }

        private async Task ConfirmUndoAsync(bool shortcuts)
        {
            if (busy) return;
            string details = shortcuts ? "Restaurer les derniers raccourcis classés ?" : "Annuler le dernier rangement des fichiers et dossiers ?";
            if (MessageBox.Show(this, details, "Restaurer les éléments", MessageBoxButtons.YesNo,
                MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes)
                await UndoAsync(shortcuts);
        }

        internal async Task UndoAsync(bool shortcuts)
        {
            if (busy) return;
            currentPlan = null;
            SetBusy(true);
            StatusLabel.Text = "Restauration en cours…";
            try
            {
                OperationResult result = await Task.Run(delegate { return organizer.Undo(shortcuts); });
                ShowResults(result.Describe());
                StatusLabel.Text = result.Moved + " élément(s) restauré(s)  •  " + result.Failed + " échec(s)";
            }
            catch (Exception error) { ShowError("Restauration interrompue", error); }
            finally { SetBusy(false); }
        }

        private void ShowResults(string text)
        {
            ResultsText.Text = text;
            ResultsText.SelectionStart = 0;
            ResultsText.SelectionLength = 0;
            ResultsText.ScrollToCaret();
        }

        private void ShowError(string title, Exception error)
        {
            ShowResults(title + "\r\n\r\n" + error.Message);
            StatusLabel.Text = title + "  •  Consultez le résultat";
        }

        private void OpenFolder(string path)
        {
            if (!Directory.Exists(path))
            {
                MessageBox.Show(this, "Ce dossier sera créé lorsque vous aurez classé des éléments.",
                    "Bureau Pro", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            OpenWithShell(path);
        }

        private void OpenWithShell(string target)
        {
            try { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true }); }
            catch (Exception error)
            {
                MessageBox.Show(this, error.Message, "Impossible d’ouvrir cet élément", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }
    }
}
