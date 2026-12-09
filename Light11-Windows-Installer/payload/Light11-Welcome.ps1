# One-time custom onboarding after the custom installer creates the local account.
# This is not Winlogon or Windows OOBE itself. No credentials are collected here.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$bg=[System.Drawing.Color]::FromArgb(20,25,35)
$surface=[System.Drawing.Color]::FromArgb(38,48,61)
$fg=[System.Drawing.Color]::FromArgb(236,242,248)
$accent=[System.Drawing.Color]::FromArgb(114,211,208)
$muted=[System.Drawing.Color]::FromArgb(159,178,192)
$form=[System.Windows.Forms.Form]::new()
$form.Text='Light11 | Welcome';$form.StartPosition='CenterScreen';$form.ClientSize=[System.Drawing.Size]::new(520,340)
$form.FormBorderStyle='FixedDialog';$form.MaximizeBox=$false;$form.MinimizeBox=$false;$form.BackColor=$bg;$form.ForeColor=$fg
$form.Font=[System.Drawing.Font]::new('Segoe UI',10)
function Label([string]$Text,[int]$X,[int]$Y,[int]$W,[int]$H,[int]$Size,$Color) {
    $label=[System.Windows.Forms.Label]::new();$label.Text=$Text;$label.Location=[System.Drawing.Point]::new($X,$Y);$label.Size=[System.Drawing.Size]::new($W,$H)
    $label.Font=[System.Drawing.Font]::new('Segoe UI',$Size);$label.ForeColor=$Color;$form.Controls.Add($label)
}
function Button([string]$Text,[int]$X,[int]$Y,[int]$W,$Color,$Fore) {
    $button=[System.Windows.Forms.Button]::new();$button.Text=$Text;$button.Location=[System.Drawing.Point]::new($X,$Y);$button.Size=[System.Drawing.Size]::new($W,43)
    $button.FlatStyle='Flat';$button.FlatAppearance.BorderSize=0;$button.BackColor=$Color;$button.ForeColor=$Fore;$form.Controls.Add($button);return $button
}
Label 'L I G H T 1 1' 28 24 450 29 13 $accent
Label 'Your local account is ready' 28 65 465 40 22 $fg
Label 'Connect to Wi-Fi or continue offline. No Microsoft account is requested by Light11.' 30 115 456 55 11 $muted
Label 'Optional sharing: off' 30 195 450 27 11 $fg
Label 'Windows updates: manual-only requested' 30 224 450 27 11 $fg
$network=Button 'Network settings' 28 270 217 $surface $fg
$done=Button 'Continue' 266 270 226 $accent $bg
$network.Add_Click({try{Start-Process 'ms-settings:network'}catch{}})
$done.Add_Click({$form.Close()})
[void]$form.ShowDialog()
