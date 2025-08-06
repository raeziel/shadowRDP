Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()


if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    [System.Windows.Forms.MessageBox]::Show("Execute como Administrador para funcionar corretamente.") | Out-Null
    exit
}

# Function to get user sessions
function Get-Sessions {
    $sessions = @()
    $output = query session | Out-String -Stream | Where-Object { $_.Trim() -ne "" }
    # Remove header manually
    $output = $output | Where-Object {$_ -notmatch 'USERNAME\s+ID\s+STATE'}
    foreach ($line in $output) {
        # Regex to capture SESSIONNAME (can be empty), USERNAME, ID, STATE
        if ($line -match '^\s*(\S*)\s+(\S+)\s+(\d+)\s+(Ativo|Active|Desconectado|Disc|Disconnected)') {
            $session = [PSCustomObject]@{
                SESSIONNAME = $matches[1]
                USERNAME    = $matches[2]
                ID          = $matches[3]
                STATE       = $matches[4]
            }
            # Filter valid user sessions (ignore Conn, Disco, Escutar, etc)
            if ($session.USERNAME -notmatch '^(Conn|Disco|Escutar|Listen|services|rdp-tcp)$' -and $session.STATE -in @('Ativo','Active','Desconectado','Disc','Disconnected')) {
                $sessions += $session
            }
        }
    }
    return $sessions
}

# Automatically detect Windows language
$winCulture = [System.Globalization.CultureInfo]::InstalledUICulture.Name
if ($winCulture -like 'pt-BR*') {
    $Idioma = 'pt-br'
} else {
    $Idioma = 'en'
}

$Textos = @{
    'pt-br' = @{
        Titulo = "Shadow RDP - Gerenciador de Sessões"
        Atualizar = "Atualizar Sessões"
        Shadow = "Conectar (Shadow)"
        Desconectar = "Desconectar Sessão"
        EnviarMsg = "Enviar Mensagem"
        SelecioneSessao = "Selecione uma sessão."
        SelecioneSessaoDesconectar = "Selecione uma sessão para desconectar."
        SelecioneSessaoMsg = "Selecione uma sessão para enviar mensagem."
        ConfirmarDesconectar = "Deseja realmente desconectar a sessão do usuário '{0}'?"
        Confirmacao = "Confirmação"
        Aguarde = "Aguarde"
        Desconectando = "Desconectando sessão..."
        SucessoDesconectar = "Sessão desconectada com sucesso."
        ErroDesconectar = "Erro ao desconectar sessão: {0}"
        EnviarMensagemTitulo = "Enviar Mensagem"
        MensagemParaUsuario = "Mensagem para o usuário: {0}"
        DigiteMensagem = "Digite uma mensagem."
        ErroEnviarMsg = "Erro ao enviar mensagem: {0}"
        ErroShadow = "Erro ao iniciar shadow: {0}"
        ColID = "ID"
        ColUsuario = "Usuário"
        ColStatus = "Status"
        ColSessao = "Sessão"
    }
    'en' = @{
        Titulo = "Shadow RDP - Session Manager"
        Atualizar = "Update Sessions"
        Shadow = "Connect (Shadow)"
        Desconectar = "Disconnect Session"
        EnviarMsg = "Send Message"
        SelecioneSessao = "Select a session."
        SelecioneSessaoDesconectar = "Select a session to disconnect."
        SelecioneSessaoMsg = "Select a session to send a message."
        ConfirmarDesconectar = "Do you really want to disconnect user session '{0}'?"
        Confirmacao = "Confirmation"
        Aguarde = "Please wait"
        Desconectando = "Disconnecting session..."
        SucessoDesconectar = "Session disconnected successfully."
        ErroDesconectar = "Error disconnecting session: {0}"
        EnviarMensagemTitulo = "Send Message"
        MensagemParaUsuario = "Message to user: {0}"
        DigiteMensagem = "Enter a message."
        ErroEnviarMsg = "Error sending message: {0}"
        ErroShadow = "Error starting shadow: {0}"
        ColID = "ID"
        ColUsuario = "User"
        ColStatus = "Status"
        ColSessao = "Session"
    }
}
$T = $Textos[$Idioma]


# Main form
$form = New-Object System.Windows.Forms.Form
$form.Text = $T.Titulo
$form.Size = New-Object System.Drawing.Size(500,350)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.MinimizeBox = $true
$form.StartPosition = 'CenterScreen'
$form.AutoSizeMode = 'GrowAndShrink'
$form.AutoSize = $false

# Set main form icon (shows in taskbar)
try {
    $scriptPath = $MyInvocation.MyCommand.Path
    if ($scriptPath) {
        $iconPath = Join-Path -Path (Split-Path -Parent $scriptPath) -ChildPath 'shadowRDP.ico'
        if (Test-Path $iconPath) {
            $form.Icon = New-Object System.Drawing.Icon($iconPath)
        }
    }
} catch {
    [System.Windows.Forms.MessageBox]::Show("Error setting icon: $_")
}

# DataGridView to display sessions in table format
$dataGrid = New-Object System.Windows.Forms.DataGridView
$dataGrid.Location = '10,10'
$dataGrid.Size = '460,220'
$dataGrid.ReadOnly = $true
$dataGrid.SelectionMode = 'FullRowSelect'
$dataGrid.MultiSelect = $false
$dataGrid.AllowUserToAddRows = $false
$dataGrid.AllowUserToDeleteRows = $false
$dataGrid.RowHeadersVisible = $false
$dataGrid.AutoSizeColumnsMode = 'Fill'
$dataGrid.ColumnCount = 4
$dataGrid.Columns[0].Name = $T.ColID
$dataGrid.Columns[1].Name = $T.ColUsuario
$dataGrid.Columns[2].Name = $T.ColStatus
$dataGrid.Columns[3].Name = $T.ColSessao
# Adjust ID column width
$dataGrid.Columns[0].Width = 30
$dataGrid.Columns[0].AutoSizeMode = 'None'
# Align Session column to the right
$dataGrid.Columns[3].DefaultCellStyle.Alignment = [System.Windows.Forms.DataGridViewContentAlignment]::MiddleRight
$form.Controls.Add($dataGrid)

# Update button
$refreshButton = New-Object System.Windows.Forms.Button
$refreshButton.Text = $T.Atualizar
$refreshButton.Location = '10,240'
$refreshButton.Width = 220
$form.Controls.Add($refreshButton)

# Shadow button
$shadowButton = New-Object System.Windows.Forms.Button
$shadowButton.Text = $T.Shadow
$shadowButton.Location = '250,240'
$shadowButton.Width = 220
$form.Controls.Add($shadowButton)

# Disconnect button
$disconnectButton = New-Object System.Windows.Forms.Button
$disconnectButton.Text = $T.Desconectar
$disconnectButton.Location = '10,280'
$disconnectButton.Width = 220
$form.Controls.Add($disconnectButton)

# Send message button
$msgButton = New-Object System.Windows.Forms.Button
$msgButton.Text = $T.EnviarMsg
$msgButton.Location = '250,280'
$msgButton.Width = 220
$form.Controls.Add($msgButton)

# Function to refresh session list
function Refresh-Sessions {
    $dataGrid.Rows.Clear()
    $global:sessions = Get-Sessions
    foreach ($s in $global:sessions) {
        $dataGrid.Rows.Add($s.ID, $s.USERNAME, $s.STATE, $s.SESSIONNAME)
    }
}

# Update event
$refreshButton.Add_Click({ Refresh-Sessions })

# Shadow event
$shadowButton.Add_Click({
    $idx = if ($dataGrid.SelectedRows.Count -gt 0) { $dataGrid.SelectedRows[0].Index } else { -1 }
    if ($idx -lt 0) {
        [System.Windows.Forms.MessageBox]::Show($T.SelecioneSessao)
        return
    }
    $session = $global:sessions[$idx]
    $id = $session.ID
    try {
        $mstscPath = "C:\\Windows\\System32\\mstsc.exe"
        Start-Process $mstscPath -ArgumentList "/shadow:$id /control /noConsentPrompt"
    } catch {
        [System.Windows.Forms.MessageBox]::Show(($T.ErroShadow -f $_))
    }
})

# Disconnect session event
$disconnectButton.Add_Click({
    $idx = if ($dataGrid.SelectedRows.Count -gt 0) { $dataGrid.SelectedRows[0].Index } else { -1 }
    if ($idx -lt 0) {
        [System.Windows.Forms.MessageBox]::Show($T.SelecioneSessaoDesconectar)
        return
    }
    $session = $global:sessions[$idx]
    $id = $session.ID
    $usuario = $session.USERNAME
    $confirm = [System.Windows.Forms.MessageBox]::Show(($T.ConfirmarDesconectar -f $usuario), $T.Confirmacao, [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)
    if ($confirm -eq [System.Windows.Forms.DialogResult]::Yes) {
        $msg = New-Object System.Windows.Forms.Form
        $msg.Text = $T.Aguarde
        $msg.Size = New-Object System.Drawing.Size(300,100)
        $msg.StartPosition = 'CenterParent'
        $label = New-Object System.Windows.Forms.Label
        $label.Text = $T.Desconectando
        $label.AutoSize = $true
        $label.Location = '50,25'
        $msg.Controls.Add($label)
        $msg.TopMost = $true
        $msg.Show()
        try {
            $logoffPath = "C:\\Windows\\System32\\logoff.exe"
            Start-Process $logoffPath -ArgumentList $id -NoNewWindow
            $msg.Close()
            [System.Windows.Forms.MessageBox]::Show($T.SucessoDesconectar)
            Refresh-Sessions
        } catch {
            $msg.Close()
            [System.Windows.Forms.MessageBox]::Show(($T.ErroDesconectar -f $_))
        }
    }
})

# Send message event
$msgButton.Add_Click({
    $idx = if ($dataGrid.SelectedRows.Count -gt 0) { $dataGrid.SelectedRows[0].Index } else { -1 }
    if ($idx -lt 0) {
        [System.Windows.Forms.MessageBox]::Show($T.SelecioneSessaoMsg)
        return
    }
    $session = $global:sessions[$idx]
    $id = $session.ID
    # Message input box
    $inputForm = New-Object System.Windows.Forms.Form
    $inputForm.Text = $T.EnviarMensagemTitulo
    $inputForm.Size = New-Object System.Drawing.Size(400,180)
    $inputForm.StartPosition = 'CenterParent'
    $label = New-Object System.Windows.Forms.Label
    $label.Text = ($T.MensagemParaUsuario -f $session.USERNAME)
    $label.Location = '10,10'
    $label.Size = '360,20'
    $inputForm.Controls.Add($label)
    $textBox = New-Object System.Windows.Forms.TextBox
    $textBox.Location = '10,40'
    $textBox.Size = '360,40'
    $textBox.Multiline = $true
    $inputForm.Controls.Add($textBox)
    $okBtn = New-Object System.Windows.Forms.Button
    $okBtn.Text = $T.EnviarMsg
    $okBtn.Location = '10,100'
    $okBtn.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $inputForm.Controls.Add($okBtn)
    $cancelBtn = New-Object System.Windows.Forms.Button
    $cancelBtn.Text = "Cancelar"
    if ($Idioma -eq "en") { $cancelBtn.Text = "Cancel" }
    $cancelBtn.Location = '120,100'
    $cancelBtn.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $inputForm.Controls.Add($cancelBtn)
    if ($inputForm.ShowDialog() -eq "OK") {
        $msgText = $textBox.Text
        if ([string]::IsNullOrWhiteSpace($msgText)) {
            [System.Windows.Forms.MessageBox]::Show($T.DigiteMensagem)
            return
        }
        try {
            $msgExe = Join-Path $env:SystemRoot 'System32\msg.exe'
            if (-not (Test-Path $msgExe)) {
            throw "msg.exe not found."
            }
            Start-Process -FilePath $msgExe -ArgumentList "$id `"$msgText`"" -NoNewWindow -Wait
        } catch {
            [System.Windows.Forms.MessageBox]::Show(($T.ErroEnviarMsg -f $_))
        }
    }
})

# Load sessions on form show
$form.Add_Shown({ Refresh-Sessions })

$form.ShowDialog() | Out-Null
