@{
    RootModule           = 'EarthMetricTime.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '6c0b1c0e-3f3a-4f0e-9a51-0e4d5f1e3a46'
    Author               = 'Earth Metric Time contributors'
    CompanyName          = 'Earth Metric Time contributors'
    Copyright            = '(c) Earth Metric Time contributors. Licensed under MIT OR Apache-2.0.'
    Description          = 'Earth Metric Time (EMT): a decimal clock and calendar. Convert, print, schedule and set the system clock using stamps such as 2026@346.534.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Core', 'Desktop')
    FunctionsToExport    = @(
        'Get-EmtDate', 'ConvertTo-EmtStamp', 'ConvertFrom-EmtStamp', 'ConvertFrom-EmtTime',
        'Format-EmtDuration', 'ConvertFrom-EmtDuration', 'Get-EmtSpokenTime', 'Get-EmtWeekYear', 'Add-EmtWeekYear', 'Set-EmtDate',
        'ConvertTo-EmtWords', 'ConvertFrom-EmtWords', 'Get-EmtUnit', 'ConvertTo-EmtDurationWords', 'ConvertFrom-EmtDurationWords', 'Get-EmtNthWeekday', 'Get-EmtNextQuarterly',
        'Get-EmtPromptString', 'Enable-EmtPrompt', 'Disable-EmtPrompt',
        'ConvertTo-EmtTriggerTime', 'New-EmtScheduledTaskTrigger'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags       = @('time', 'date', 'calendar', 'clock', 'metric', 'emt')
            ProjectUri = 'https://github.com/wrodenbusch/metric-time'
            LicenseUri = 'https://github.com/wrodenbusch/metric-time/blob/main/os/windows/LICENSE-MIT'
        }
    }
}
