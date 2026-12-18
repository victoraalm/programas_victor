# Instalador dos programas (QueueFlow, Central Armazém e os próximos).
# Mostra a lista de programas, a versão instalada e a mais recente de cada um; instala ou atualiza o escolhido
# (ou todos) do mesmo jeito que a instalação manual: baixa o <programa>.zip da última release, confere o SHA-256,
# extrai e roda o "Instalar <programa>.cmd" que vem dentro do zip. Não precisa de administrador.
# A lista vem do programas.json do repositório público victoraalm/programas_victor; sem internet para a lista, usa a cópia
# que fica ao lado deste arquivo (ou a lista embutida abaixo).
param(
    [switch]$Listar,          # só mostra a situação de cada programa e sai (não instala nada)
    [string]$Lista            # só para teste: caminho de um programas.json local
)
$ErrorActionPreference = 'Stop'
$Servidor = 'https://github.com'
$ListaUrl = 'https://raw.githubusercontent.com/victoraalm/programas_victor/main/programas.json'
$Base = Join-Path $env:LOCALAPPDATA 'PROGRAMAS_VICTOR'
$Temp = Join-Path $env:TEMP 'PROGRAMAS_VICTOR_instalador'

function Say([string]$m, [string]$c = 'Gray') { Write-Host $m -ForegroundColor $c }

# Rede da empresa: proxy do Windows com o login da pessoa, TLS 1.2 (igual ao atualizar.ps1 dos programas)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
try { [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials } catch { }

function Novo-WebClient {
    $wc = New-Object Net.WebClient
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['User-Agent'] = 'instalador-programas'
    return $wc
}

function Ler-Lista {
    $txt = $null; $origem = ''
    if ($Lista) { $txt = [IO.File]::ReadAllText($Lista, [Text.Encoding]::UTF8); $origem = 'arquivo de teste' }
    if (-not $txt) {
        try { $txt = (Novo-WebClient).DownloadString("$ListaUrl`?t=$([DateTime]::UtcNow.Ticks)"); $origem = 'GitHub' } catch { }
    }
    if (-not $txt) {
        $local = Join-Path (Split-Path $PSScriptRoot -Parent) 'programas.json'
        if (Test-Path $local) { $txt = [IO.File]::ReadAllText($local, [Text.Encoding]::UTF8); $origem = 'cópia local (sem acesso à lista no GitHub)' }
    }
    if (-not $txt) { throw 'Não consegui ler a lista de programas (nem no GitHub, nem a cópia local).' }
    $j = $txt | ConvertFrom-Json
    return @{ programas = @($j.programas); origem = $origem }
}

# Última versão publicada: releases/latest redireciona para .../releases/tag/vX.Y.Z (sem a API do GitHub,
# que limita 60 consultas por hora por IP e a empresa sai toda pelo mesmo IP)
function Ultima-Versao([string]$repo) {
    try {
        $req = [Net.HttpWebRequest]::Create("$Servidor/$repo/releases/latest")
        $req.AllowAutoRedirect = $false; $req.Method = 'HEAD'; $req.UserAgent = 'instalador-programas'; $req.Timeout = 20000
        $resp = $req.GetResponse()
        try { $loc = $resp.Headers['Location'] } finally { $resp.Close() }
        if ($loc -match '/releases/tag/([^/?#]+)$') { return $Matches[1] }
        return $null   # sem release publicada (o GitHub manda para a lista de releases)
    } catch [Net.WebException] {
        $r = $_.Exception.Response
        if ($r -and [int]$r.StatusCode -eq 404) { return $null }
        throw
    }
}

function Versao-Instalada($p) {
    $pj = Join-Path (Join-Path $Base $p.pasta) 'programa.json'
    if (-not (Test-Path $pj)) { return $null }
    try { return ([IO.File]::ReadAllText($pj, [Text.Encoding]::UTF8) | ConvertFrom-Json).versao } catch { return '?' }
}

function Comparar([string]$a, [string]$b) {   # -1, 0, 1 (versões X.Y.Z; "v" na frente é ignorado)
    $pa = @((($a -replace '^v', '') -split '[^\d]+') | Where-Object { $_ -ne '' } | ForEach-Object { [int]$_ })
    $pb = @((($b -replace '^v', '') -split '[^\d]+') | Where-Object { $_ -ne '' } | ForEach-Object { [int]$_ })
    for ($i = 0; $i -lt [Math]::Max($pa.Count, $pb.Count); $i++) {
        $x = if ($i -lt $pa.Count) { $pa[$i] } else { 0 }
        $y = if ($i -lt $pb.Count) { $pb[$i] } else { 0 }
        if ($x -lt $y) { return -1 }
        if ($x -gt $y) { return 1 }
    }
    return 0
}

function Situacao($p) {
    $s = [ordered]@{ p = $p; instalada = $null; ultima = $null; estado = ''; precisa = $false }
    $s.instalada = Versao-Instalada $p
    try { $s.ultima = Ultima-Versao $p.repo } catch { $s.estado = 'sem conexão com o GitHub'; return $s }
    if (-not $s.ultima) { $s.estado = 'ainda sem versão publicada'; return $s }
    if (-not $s.instalada) { $s.estado = 'não instalado'; $s.precisa = $true }
    elseif ($s.instalada -eq '?') { $s.estado = 'instalado (versão não lida)'; $s.precisa = $true }
    else {
        $c = -1; try { $c = Comparar $s.instalada $s.ultima } catch { }   # sem conseguir comparar: oferece instalar
        if ($c -lt 0) { $s.estado = 'versão nova disponível'; $s.precisa = $true } else { $s.estado = 'em dia' }
    }
    return $s
}

function Mostrar($sits, [string]$origem) {
    Clear-Host
    Say '==============================================================' 'Cyan'
    Say '  Instalador dos programas' 'Cyan'
    Say '==============================================================' 'Cyan'
    Say "  Lista: $origem" 'DarkGray'
    Say ''
    $i = 0
    foreach ($s in $sits) {
        $i++
        $cor = switch -Wildcard ($s.estado) { 'em dia' { 'Green' } 'versão nova*' { 'Yellow' } 'não instalado' { 'White' } default { 'DarkGray' } }
        $inst = if ($s.instalada) { $s.instalada } else { '-' }
        $ult = if ($s.ultima) { $s.ultima -replace '^v', '' } else { '-' }
        Say ("  {0}. {1}" -f $i, $s.p.titulo) $cor
        Say ("     {0}" -f $s.p.descricao) 'DarkGray'
        Say ("     instalada: {0}   mais recente: {1}   ({2})" -f $inst, $ult, $s.estado) $cor
        Say ''
    }
}

function Instalar($s) {
    $p = $s.p
    if (-not $s.ultima) { Say "  $($p.titulo): $($s.estado). Nada a fazer." 'DarkGray'; return $false }
    $tag = $s.ultima
    $pasta = Join-Path $Temp "$($p.pasta)\$tag"
    $zip = Join-Path $pasta $p.zip
    $ext = Join-Path $pasta 'extraido'
    New-Item -ItemType Directory -Force -Path $pasta | Out-Null
    $baixar = "$Servidor/$($p.repo)/releases/download/$tag"
    Say ''
    Say "  $($p.titulo) $($tag -replace '^v',''): baixando..." 'Cyan'
    $wc = Novo-WebClient
    $hashEsperado = ($wc.DownloadString("$baixar/$($p.zip).sha256") -split '\s+')[0].Trim().ToUpper()
    $wc.DownloadFile("$baixar/$($p.zip)", $zip)
    $hash = (Get-FileHash -Algorithm SHA256 -Path $zip).Hash.ToUpper()
    if ($hash -ne $hashEsperado) { throw "o arquivo baixado não confere com o SHA-256 da release (download incompleto ou alterado). Nada foi instalado." }
    Say '  Conferido (SHA-256). Extraindo...' 'Gray'
    if (Test-Path $ext) { $ext = Join-Path $pasta ("extraido_" + [DateTime]::Now.ToString('HHmmss')) }
    Expand-Archive -Path $zip -DestinationPath $ext -Force
    $cmd = Get-ChildItem -Path $ext -Filter 'Instalar*.cmd' -File | Select-Object -First 1
    if (-not $cmd) { $cmd = Get-ChildItem -Path $ext -Filter 'Instalar*.cmd' -File -Recurse | Select-Object -First 1 }
    if (-not $cmd) { throw "o zip não tem o 'Instalar $($p.titulo).cmd'." }
    Say "  Rodando '$($cmd.Name)' (a mesma instalação de sempre)..." 'Gray'
    Say ''
    $pr = Start-Process -FilePath $env:ComSpec -ArgumentList '/c', ('"' + $cmd.FullName + '"') -WorkingDirectory $cmd.DirectoryName -NoNewWindow -Wait -PassThru
    if ($pr.ExitCode -ne 0) { throw "o instalador do programa terminou com erro (código $($pr.ExitCode))." }
    return $true
}

# ---------------------------------------------------------------- início
try { $l = Ler-Lista } catch { Say "ERRO: $($_.Exception.Message)" 'Red'; Read-Host 'Aperte Enter para fechar'; exit 1 }
$progs = $l.programas
if ($Listar) {
    foreach ($p in $progs) { $s = Situacao $p; "{0} | instalada={1} | mais recente={2} | {3}" -f $p.titulo, $s.instalada, $s.ultima, $s.estado }
    exit 0
}
while ($true) {
    Say '  Lendo as versões...' 'DarkGray'
    $sits = @($progs | ForEach-Object { Situacao $_ })
    Mostrar $sits $l.origem
    Say '  Digite o número do programa para instalar ou atualizar,' 'White'
    Say '  T para instalar ou atualizar todos os que precisam,' 'White'
    Say '  A para atualizar a lista, ou S para sair.' 'White'
    $op = (Read-Host '  Opção').Trim().ToUpper()
    if ($op -in @('S', '')) { break }
    if ($op -eq 'A') { continue }
    $alvo = @()
    if ($op -eq 'T') {
        $alvo = @($sits | Where-Object { $_.precisa })
        if (-not $alvo.Count) { Say '  Todos já estão em dia (ou ainda sem versão publicada).' 'Green'; Read-Host '  Enter para voltar'; continue }
    } elseif ($op -match '^\d+$' -and [int]$op -ge 1 -and [int]$op -le $sits.Count) {
        $alvo = @($sits[[int]$op - 1])
    } else { Say '  Opção não reconhecida.' 'Yellow'; Start-Sleep -Seconds 2; continue }
    foreach ($s in $alvo) {
        try { [void](Instalar $s) } catch { Say "  ERRO em $($s.p.titulo): $($_.Exception.Message)" 'Red' }
    }
    Read-Host '  Enter para voltar ao menu'
}
