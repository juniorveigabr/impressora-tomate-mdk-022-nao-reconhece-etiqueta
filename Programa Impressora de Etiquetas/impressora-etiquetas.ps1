# Programinha da MDK-022 (janela): prepara a impressora para cada rolo. Predefinições em rolos.csv.
# A força do sensor (SET GAP) só vale depois de DESLIGAR e LIGAR; por isso o passo a passo pede o reinício.
# Abrir: dois cliques em "Abrir Impressora de Etiquetas.bat".
# Testes: -Simular (não manda nada à impressora)  |  -Fotos <pasta> (gera prints das telas e fecha; junto com -Simular)
param([switch]$Simular, [string]$Fotos = '')

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

if (-not ('UsbPrn' -as [type])) {
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Threading; using System.Collections.Generic;
public static class UsbPrn {
  static Guid G = new Guid("28d78fad-5a12-11d1-ae5b-0000f803a8c2");
  [DllImport("setupapi.dll", SetLastError=true)] static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr e, IntPtr h, int f);
  [DllImport("setupapi.dll", SetLastError=true)] static extern bool SetupDiEnumDeviceInterfaces(IntPtr s, IntPtr d, ref Guid g, int i, ref SP_DID did);
  [DllImport("setupapi.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr s, ref SP_DID did, IntPtr buf, int size, out int req, IntPtr d);
  [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr s);
  [StructLayout(LayoutKind.Sequential)] struct SP_DID { public int cbSize; public Guid g; public int flags; public IntPtr r; }
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr CreateFile(string n, uint a, uint s, IntPtr sa, uint c, uint f, IntPtr t);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool WriteFile(IntPtr h, byte[] b, int n, out int w, IntPtr o);
  [DllImport("kernel32.dll")] static extern bool CancelIoEx(IntPtr h, IntPtr o);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  public static List<string> Paths() {
    var list = new List<string>(); Guid g = G;
    IntPtr s = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, 0x12);
    for (int i = 0; ; i++) {
      var did = new SP_DID(); did.cbSize = Marshal.SizeOf(did);
      if (!SetupDiEnumDeviceInterfaces(s, IntPtr.Zero, ref g, i, ref did)) break;
      int req; SetupDiGetDeviceInterfaceDetail(s, ref did, IntPtr.Zero, 0, out req, IntPtr.Zero);
      IntPtr buf = Marshal.AllocHGlobal(req); Marshal.WriteInt32(buf, IntPtr.Size == 8 ? 8 : 6);
      if (SetupDiGetDeviceInterfaceDetail(s, ref did, buf, req, out req, IntPtr.Zero)) list.Add(Marshal.PtrToStringUni(buf + 4));
      Marshal.FreeHGlobal(buf);
    }
    SetupDiDestroyDeviceInfoList(s); return list;
  }
  // true se a impressora aceitou os dados em ate timeoutMs
  public static bool Send(string path, byte[] data, int timeoutMs) {
    IntPtr h = CreateFile(path, 0xC0000000u, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
    if (h == new IntPtr(-1)) return false;
    try {
      int w = 0; bool ok = false;
      var t = new Thread(() => { ok = WriteFile(h, data, data.Length, out w, IntPtr.Zero); }); t.IsBackground = true; t.Start();
      if (!t.Join(timeoutMs)) { CancelIoEx(h, IntPtr.Zero); t.Join(1000); return false; }
      return ok && w == data.Length;
    } finally { CloseHandle(h); }
  }
}
'@
}

$pasta    = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$arqRolos = Join-Path $pasta 'rolos.csv'
if ($Simular) {   # no modo teste trabalha numa cópia, para não mexer nas predefinições de verdade
    $copia = Join-Path $env:TEMP 'rolos-modo-teste.csv'; Copy-Item $arqRolos $copia -Force; $arqRolos = $copia
}
$escada   = @(15, 12, 10, 7, 4)          # forças tentadas em ordem (15 = luz mais forte)
$script:enviados = New-Object System.Collections.ArrayList

# ---------- lógica ----------
function Caminho-Impressora { [UsbPrn]::Paths() | Where-Object { $_ -match 'vid_0483' } | Select-Object -First 1 }
function Enviar([string]$texto) {
    [void]$script:enviados.Add($texto)
    if ($Simular) { return $true }
    $p = Caminho-Impressora
    if (-not $p) { return $false }
    return [UsbPrn]::Send($p, [Text.Encoding]::ASCII.GetBytes($texto), 3000)
}
function Ler-Rolos { @(Import-Csv $arqRolos -Delimiter ';') }
function Gravar-Rolos($rolos) { $rolos | Export-Csv $arqRolos -Delimiter ';' -NoTypeInformation -Encoding UTF8 }
# Próxima força a tentar: primeiro as mais fracas que a atual (da maior para a menor), depois as mais fortes.
function Proxima-Forca([int]$atual, $tentadas) {
    $livres = $escada | Where-Object { $tentadas -notcontains $_ }
    $abaixo = $livres | Where-Object { $_ -lt $atual } | Sort-Object -Descending | Select-Object -First 1
    if ($null -ne $abaixo) { return $abaixo }
    return ($livres | Where-Object { $_ -gt $atual } | Sort-Object | Select-Object -First 1)
}
function Texto-Teste($r, $forca) {
    $w = [int]$r.largura_mm * 8; $h = [int]$r.altura_mm * 8      # 8 pontos por mm (203 dpi)
    "SIZE $($r.largura_mm) mm, $($r.altura_mm) mm`r`nGAP $($r.espaco_mm) mm, 0 mm`r`nDIRECTION 0,0`r`nCLS`r`n" +
    "BOX 16,16,$($w-16),$($h-16),3`r`nTEXT 40,40,`"3`",0,1,1,`"TESTE $($r.nome)`"`r`n" +
    "TEXT 40,90,`"2`",0,1,1,`"sensor $forca`"`r`nPRINT 1,1`r`n"
}
function Aviso([string]$msg, [string]$titulo = 'Impressora de Etiquetas') {
    if ($Fotos) { return }
    [void][System.Windows.Forms.MessageBox]::Show($msg, $titulo, 'OK', 'Information')
}
$msgSemImpressora = "Não consegui falar com a impressora.`n`nConfira se ela está LIGADA e no cabo USB.`nSe a luz estiver vermelha, desligue e ligue, e tente de novo."

# ---------- janela ----------
$corVermelho = [Drawing.Color]::FromArgb(220, 38, 38)
$corVerde    = [Drawing.Color]::FromArgb(22, 163, 74)
$corCinza    = [Drawing.Color]::FromArgb(100, 116, 139)
$corFundo    = [Drawing.Color]::FromArgb(248, 250, 252)
function Fonte($tam, $negrito = $false) { New-Object Drawing.Font('Segoe UI', $tam, $(if ($negrito) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular })) }
function Botao($texto, $cor, $x, $y, $w, $h, $tam = 12) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $texto; $b.SetBounds($x, $y, $w, $h); $b.Font = Fonte $tam $true
    $b.BackColor = $cor; $b.ForeColor = [Drawing.Color]::White; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.Cursor = [Windows.Forms.Cursors]::Hand
    return $b
}
function Rotulo($texto, $x, $y, $w, $h, $fonte, $cor = [Drawing.Color]::FromArgb(15, 23, 42)) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $texto; $l.SetBounds($x, $y, $w, $h); $l.Font = $fonte; $l.ForeColor = $cor
    return $l
}

$form = New-Object Windows.Forms.Form
$form.Text = 'Impressora de Etiquetas MDK-022'
$form.ClientSize = New-Object Drawing.Size(700, 620)
$form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false
$form.BackColor = $corFundo

$topo = New-Object Windows.Forms.Panel; $topo.Dock = 'Top'; $topo.Height = 80; $topo.BackColor = $corVermelho
$topo.Controls.Add((Rotulo 'Impressora de Etiquetas' 20 10 500 40 (Fonte 20 $true) ([Drawing.Color]::White)))
$lblStatus = Rotulo '' 22 48 660 26 (Fonte 11) ([Drawing.Color]::White)
$topo.Controls.Add($lblStatus)

$inicio = New-Object Windows.Forms.Panel; $inicio.SetBounds(0, 80, 700, 540); $inicio.AutoScroll = $true
$passos = New-Object Windows.Forms.Panel; $passos.SetBounds(0, 80, 700, 540); $passos.Visible = $false
$form.Controls.AddRange(@($passos, $inicio, $topo))

function Atualizar-Status {
    if ($Fotos) { $lblStatus.Text = '●  Impressora conectada no USB'; return }   # prints de exemplo
    if ($Simular) { $lblStatus.Text = 'MODO TESTE: nada é enviado à impressora'; return }
    if (Caminho-Impressora) { $lblStatus.Text = '●  Impressora conectada no USB' }
    else { $lblStatus.Text = '●  Impressora NÃO encontrada: ligue e confira o cabo USB' }
}

# ----- tela inicial -----
function Montar-Inicio {
    $inicio.Controls.Clear()
    $inicio.Controls.Add((Rotulo 'Qual rolo você vai usar?' 30 18 640 34 (Fonte 16 $true)))
    $inicio.Controls.Add((Rotulo 'Troque o rolo e clique em "Configurar". O programa ensina o resto, passo a passo.' 30 52 640 24 (Fonte 11) $corCinza))
    $rolos = Ler-Rolos
    $y = 90
    for ($i = 0; $i -lt $rolos.Count; $i++) {
        $r = $rolos[$i]
        $card = New-Object Windows.Forms.Panel; $card.SetBounds(30, $y, 620, 96); $card.BackColor = [Drawing.Color]::White
        $card.BorderStyle = 'FixedSingle'
        $card.Controls.Add((Rotulo "Rolo $($r.nome)" 16 12 300 32 (Fonte 15 $true)))
        $card.Controls.Add((Rotulo "$($r.largura_mm) × $($r.altura_mm) mm" 18 54 110 24 (Fonte 10) $corCinza))
        $card.Controls.Add((Rotulo 'Sensor:' 140 54 60 24 (Fonte 10 $true) $corCinza))
        $num = New-Object Windows.Forms.NumericUpDown
        $num.SetBounds(202, 50, 60, 28); $num.Minimum = 0; $num.Maximum = 15; $num.Font = Fonte 11 $true
        $num.Value = [Math]::Max(0, [Math]::Min(15, [int]$r.forca)); $num.Tag = $i
        $num.Add_ValueChanged({ param($s, $e) $rs = Ler-Rolos; $rs[[int]$s.Tag].forca = "$([int]$s.Value)"; Gravar-Rolos $rs })
        $card.Controls.Add($num)
        $bConf = Botao 'Configurar' $corVerde 330 22 150 50 13
        $bConf.Tag = $i; $bConf.Add_Click({ param($s, $e) Iniciar-Passos ([int]$s.Tag) })
        $bTeste = Botao 'Teste' $corCinza 492 22 110 50 12
        $bTeste.Tag = $i; $bTeste.Add_Click({ param($s, $e) Imprimir-Teste ([int]$s.Tag) })
        $card.Controls.AddRange(@($bConf, $bTeste))
        $inicio.Controls.Add($card)
        $y += 110
    }
    $inicio.Controls.Add((Rotulo ' ' 30 $y 10 10 (Fonte 8)))   # folga no fim da rolagem
}
# barra fixa embaixo da tela inicial (não some quando há muitos rolos)
$rodape = New-Object Windows.Forms.Panel; $rodape.SetBounds(0, 550, 700, 70); $rodape.BackColor = [Drawing.Color]::FromArgb(226, 232, 240)
$bNovo = Botao '+ Novo rolo' $corVermelho 30 10 196 50 11
$bNovo.Add_Click({ Dialogo-Novo-Rolo })
$bAuto = Botao 'Autoteste' $corCinza 242 10 196 50 11
$bAuto.Add_Click({ Fazer-Autoteste })
$bVer = Botao 'Verificar impressora' $corCinza 454 10 196 50 11
$bVer.Add_Click({ Atualizar-Status })
$rodape.Controls.AddRange(@($bNovo, $bAuto, $bVer))
$inicio.Height = 470
$form.Controls.Add($rodape)

# devolve '' se deu certo, ou a mensagem do que está errado
function Adicionar-Rolo([string]$nome, [string]$larg, [string]$alt, [string]$esp) {
    $nome = $nome.Trim() -replace '[;"]', ''
    if (-not $nome) { return 'Escreva um nome para o rolo.' }
    foreach ($par in @(@('Largura', $larg, 20, 110), @('Altura', $alt, 10, 300), @('Espaço', $esp, 0, 20))) {
        $v = 0
        if (-not [int]::TryParse(($par[1] -replace '\s', ''), [ref]$v) -or $v -lt $par[2] -or $v -gt $par[3]) {
            return "$($par[0]) deve ser um número inteiro em mm, entre $($par[2]) e $($par[3])."
        }
    }
    $rolos = Ler-Rolos
    if ($rolos | Where-Object { $_.nome -eq $nome }) { return "Já existe um rolo chamado $nome." }
    $novo = [pscustomobject]@{ nome = $nome; largura_mm = [int]$larg; altura_mm = [int]$alt; espaco_mm = [int]$esp; forca = 15 }
    $script:ultimoRolos = @($rolos) + $novo
    Gravar-Rolos $script:ultimoRolos
    return ''
}
function Dialogo-Novo-Rolo {
    $d = New-Object Windows.Forms.Form
    $d.Text = 'Novo rolo'; $d.ClientSize = New-Object Drawing.Size(420, 330); $d.StartPosition = 'CenterParent'
    $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.BackColor = $corFundo
    $campos = @{}
    $y = 20
    foreach ($c in @(@('nome', 'Nome (ex.: Etiqueta 50x30)', ''), @('larg', 'Largura em mm', ''), @('alt', 'Altura em mm', ''), @('esp', 'Espaço entre etiquetas em mm', '3'))) {
        $d.Controls.Add((Rotulo $c[1] 20 $y 380 22 (Fonte 10 $true) $corCinza))
        $t = New-Object Windows.Forms.TextBox; $t.SetBounds(20, $y + 22, 380, 28); $t.Font = Fonte 12; $t.Text = $c[2]
        $d.Controls.Add($t); $campos[$c[0]] = $t
        $y += 62
    }
    $ok = Botao 'Salvar' $corVerde 20 ($y + 4) 180 46 12
    $cancel = Botao 'Cancelar' $corCinza 220 ($y + 4) 180 46 12
    $ok.Add_Click({
        $erro = Adicionar-Rolo $campos['nome'].Text $campos['larg'].Text $campos['alt'].Text $campos['esp'].Text
        if ($erro) { [void][Windows.Forms.MessageBox]::Show($erro, 'Novo rolo') } else { $d.DialogResult = 'OK'; $d.Close() }
    })
    $cancel.Add_Click({ $d.Close() })
    $d.Controls.AddRange(@($ok, $cancel))
    if ($d.ShowDialog($form) -eq 'OK') { Montar-Inicio }
}

function Imprimir-Teste([int]$i) {
    $r = (Ler-Rolos)[$i]
    if (Enviar (Texto-Teste $r $r.forca)) { Aviso "Etiqueta de teste enviada para o rolo $($r.nome)." }
    else { Aviso $msgSemImpressora }
}
function Fazer-Autoteste {
    if (Enviar "SELFTEST`r`n") { Aviso "Autoteste enviado.`n`nSe não sair nada, desligue e ligue a impressora e clique de novo (ela só obedece logo depois de ligada)." }
    else { Aviso $msgSemImpressora }
}

# ----- passo a passo -----
$lblRolo  = Rotulo '' 30 18 640 36 (Fonte 17 $true) $corVermelho
$lblPasso = Rotulo '' 32 56 640 24 (Fonte 11 $true) $corCinza
$lblNota  = Rotulo '' 30 84 640 26 (Fonte 11 $true) ([Drawing.Color]::FromArgb(180, 83, 9))
$lblInstr = Rotulo '' 30 116 640 220 (Fonte 16)
$btnProx  = Botao 'Pronto, próximo  ›' $corVerde 390 360 280 64 14
$btnSim   = Botao 'Saiu certo' $corVerde 30 360 300 64 15
$btnNao   = Botao 'Saiu errado' $corVermelho 370 360 300 64 15
$btnVoltar = Botao 'Voltar ao início' $corCinza 30 450 220 46 11
$passos.Controls.AddRange(@($lblRolo, $lblPasso, $lblNota, $lblInstr, $btnProx, $btnSim, $btnNao, $btnVoltar))

function Mostrar-Passo {
    $r = $script:rolo
    $lblRolo.Text = "Rolo $($r.nome)"
    $btnProx.Visible = $false; $btnSim.Visible = $false; $btnNao.Visible = $false
    $btnVoltar.Text = 'Voltar ao início'
    switch ($script:passo) {
        1 { $lblPasso.Text = "PASSO 1 DE 4   ·   sensor $($script:forca)"
            $lblInstr.Text = "Coloque o rolo $($r.nome) na impressora e deixe ela LIGADA.`n`nSe a luz estiver vermelha, desligue e ligue antes.`n`nDepois clique em Próximo."
            $btnProx.Visible = $true }
        2 { $lblPasso.Text = "PASSO 2 DE 4   ·   sensor $($script:forca)"
            $lblInstr.Text = "Agora DESLIGUE a impressora, espere 3 segundos e LIGUE de novo.`n`n(O ajuste do sensor só vale depois disso.)"
            $btnProx.Visible = $true }
        3 { $lblPasso.Text = "PASSO 3 DE 4   ·   sensor $($script:forca)"
            $lblInstr.Text = "Quando a luz ficar VERDE, SEGURE o botão FEED por 3 segundos e solte.`n`nEla vai puxar algumas etiquetas e parar sozinha. Espere parar e clique em Próximo."
            $btnProx.Visible = $true }
        4 { $lblPasso.Text = "PASSO 4 DE 4   ·   sensor $($script:forca)"
            $lblInstr.Text = "Saiu uma etiqueta de teste.`n`nA caixa preta ficou DENTRO de uma etiqueta só, e a luz ficou VERDE?"
            $btnSim.Visible = $true; $btnNao.Visible = $true }
        5 { $lblPasso.Text = 'PRONTO'
            $lblNota.Text = ''
            $lblInstr.Text = "Tudo certo! O rolo $($r.nome) está configurado (sensor $($script:forca)).`n`nPode imprimir normalmente."
            $btnVoltar.Text = 'Concluir' }
        6 { $lblPasso.Text = 'NÃO DEU CERTO'
            $lblNota.Text = ''
            $lblInstr.Text = "Testei todas as forças do sensor ($($escada -join ', ')) e nenhuma funcionou com este rolo.`n`nAnote o que aconteceu e veja o arquivo LEIA-ME.txt, nesta mesma pasta." }
    }
}
function Iniciar-Passos([int]$i) {
    $script:indice = $i
    $script:rolo = (Ler-Rolos)[$i]
    $script:forca = [int]$script:rolo.forca
    $script:tentadas = @($script:forca)
    $script:passo = 1
    $lblNota.Text = ''
    $inicio.Visible = $false; $rodape.Visible = $false; $passos.Visible = $true
    Mostrar-Passo
}
function Avancar {
    switch ($script:passo) {
        1 { if (-not (Enviar "SET GAP $($script:forca)`r`n")) { Aviso $msgSemImpressora; return }; $script:passo = 2 }
        2 { $script:passo = 3 }
        3 { if (-not (Enviar (Texto-Teste $script:rolo $script:forca))) { Aviso $msgSemImpressora; return }; $script:passo = 4 }
    }
    Mostrar-Passo
}
function Responder([bool]$certo) {
    if ($certo) {
        $rolos = Ler-Rolos; $rolos[$script:indice].forca = "$($script:forca)"; Gravar-Rolos $rolos
        $script:passo = 5; Mostrar-Passo; return
    }
    $prox = Proxima-Forca $script:forca $script:tentadas
    if ($null -eq $prox) { $script:passo = 6; Mostrar-Passo; return }
    $script:forca = [int]$prox; $script:tentadas += $script:forca
    $lblNota.Text = "Vamos tentar de novo com o sensor em $($script:forca)."
    $script:passo = 1; Mostrar-Passo
}
function Voltar-Inicio { $passos.Visible = $false; Montar-Inicio; $inicio.Visible = $true; $rodape.Visible = $true }

$btnProx.Add_Click({ Avancar })
$btnSim.Add_Click({ Responder $true })
$btnNao.Add_Click({ Responder $false })
$btnVoltar.Add_Click({ Voltar-Inicio })

Montar-Inicio
Atualizar-Status

if ($Fotos) {
    # Gera um print de cada tela (fora da tela do usuário) e fecha.
    New-Item -ItemType Directory -Force $Fotos | Out-Null
    $form.StartPosition = 'Manual'; $form.Location = New-Object Drawing.Point(-3000, -3000); $form.ShowInTaskbar = $false
    $form.Show(); [Windows.Forms.Application]::DoEvents()
    function Foto($nome) { [Windows.Forms.Application]::DoEvents(); $bmp = New-Object Drawing.Bitmap($form.Width, $form.Height); $form.DrawToBitmap($bmp, (New-Object Drawing.Rectangle(0, 0, $form.Width, $form.Height))); $bmp.Save((Join-Path $Fotos "$nome.png")); $bmp.Dispose() }
    Foto '1-inicio'
    Iniciar-Passos 0; Foto '2-passo1'
    Avancar; Foto '3-passo2'
    Avancar; Foto '4-passo3'
    Avancar; Foto '5-passo4'
    Responder $false; Foto '6-tentar-de-novo'
    Avancar; Avancar; Avancar; Responder $true; Foto '7-pronto'
    Iniciar-Passos 1; foreach ($k in 1..5) { Avancar; Avancar; Avancar; Responder $false }; Foto '8-nao-deu'
    Write-Host "forças tentadas no rolo 2: $($script:tentadas -join ', ')"
    Write-Host "ordem a partir de 9: $((& { $t=@(9); $f=9; while($true){ $n=Proxima-Forca $f $t; if($null -eq $n){break}; $t+=$n; $f=$n }; $t }) -join ', ')"
    Write-Host "erro esperado (altura 0): $(Adicionar-Rolo 'X' '50' '0' '3')"
    Write-Host "erro esperado (sem nome): $(Adicionar-Rolo '  ' '50' '30' '3')"
    Write-Host "novo rolo ok: [$(Adicionar-Rolo 'Etiqueta 50x30' '50' '30' '2')]"
    Write-Host "repetido: $(Adicionar-Rolo 'Etiqueta 50x30' '50' '30' '2')"
    Voltar-Inicio; Foto '9-inicio-com-novo'
    $rs = Ler-Rolos; Write-Host "rolos agora: $(($rs | ForEach-Object { "$($_.nome)=$($_.forca)" }) -join ' | ')"
    Write-Host "comandos que seriam enviados: $($script:enviados.Count)"
    $script:enviados | Select-Object -First 3 | ForEach-Object { Write-Host "  > $($_ -replace "`r`n", ' | ')" }
    $form.Close(); return
}
[void]$form.ShowDialog()
