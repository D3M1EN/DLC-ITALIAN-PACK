Italian Pack for Need for Speed: The Run
========================================

1. Unpack this whole archive. Do not run INSTALL.cmd from inside the zip.
2. Run INSTALL.cmd and confirm the game folder.
3. Start the game with:
      <game folder>\ItalianPack\PLAY.cmd

PLAY.cmd checks for updates quietly, at most once a day. If a newer version
exists it asks one question:

    Update now? [Y/N]

  N  -> the game starts on the version you already have
  Y  -> only the small patch is downloaded, never the whole installer

Flags:
    PLAY.cmd --force-update   check right now
    PLAY.cmd --skip-update    start without touching the network

Requirements: Windows 10 1803 or newer. No Python, no .NET, no PowerShell.

Your files are never destroyed silently: before anything is overwritten it is
copied to <game folder>\ItalianPack\BACKUPS\. To uninstall, copy those files
back and delete the ItalianPack folder.

Logs: <game folder>\ItalianPack\logs\
Issues: https://github.com/D3M1EN/DLC-ITALIAN-PACK/issues
