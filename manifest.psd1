@{
    ProjectName        = 'win-icon-switcher'
    Version            = '1.0.0'
    Description        = 'Replace desktop shortcut icons from a generated icon pool, with backup and one-command rollback.'
    Author             = 'luosedebai'
    License            = 'MIT'
    ProjectUri         = 'https://github.com/luosedebai/win-icon-switcher'
    PowerShellVersion  = '5.1'
    Platform           = 'Windows 10, Windows 11'
    EntryPoint         = 'IconSwitcher.cmd'
    Files              = @(
        'IconSwitcher.ps1'
        'IconSwitcher.cmd'
        'README.md'
        'LICENSE'
    )
}
