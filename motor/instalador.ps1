# Instalador dos programas (QueueFlow, Central Armazém e os próximos).
# Mostra a lista de programas, a versão instalada e a mais recente de cada um; instala ou atualiza o escolhido
# (ou todos) do mesmo jeito que a instalação manual: baixa o <programa>.zip da última release, confere o SHA-256,
# extrai e roda o "Instalar <programa>.cmd" que vem dentro do zip. Não precisa de administrador.
# Recuperar (1.1.0): para o programa que não abre mais. Tira só o que é do programa, que vai para a Lixeira, e instala de novo a versão
# mais recente; o login e os ajustes ficam (veja a função Recuperar).
# A lista vem do programas.json do repositório público victoraalm/programas_victor; sem internet para a lista, usa a cópia
# que fica ao lado deste arquivo (ou a lista embutida abaixo).
param(
    [switch]$Listar,          # só mostra a situação de cada programa e sai (não instala nada)
    [string]$Lista,           # só para teste: caminho de um programas.json local
    [string]$PastaTeste,      # só para teste: uma pasta deste PC no lugar do GitHub (nenhum download)
    [switch]$SoFuncoes        # só para teste: carrega as funções e não abre o menu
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
    if ($PastaTeste) { $f = Join-Path $PastaTeste "$repo\ultima.txt"; if (Test-Path -LiteralPath $f) { return [IO.File]::ReadAllText($f).Trim() }; return $null }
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

# O programa.json de uma pasta: 'bom', 'falta', 'ruim' (vazio, cortado, estragado) ou 'preso' (outro programa não deixa ler)
function Ler-Programa([string]$pasta) {
    $arq = Join-Path $pasta 'programa.json'; $txt = $null
    for ($k = 1; $k -le 3 -and $null -eq $txt; $k++) {
        if (-not (Test-Path -LiteralPath $arq)) { return @{ estado = 'falta' } }
        try { $txt = [IO.File]::ReadAllText($arq, [Text.Encoding]::UTF8) } catch { Start-Sleep -Milliseconds 300 }
    }
    if ($null -eq $txt) { return @{ estado = 'preso' } }
    try {
        $j = $txt | ConvertFrom-Json
        if ($j.nome -and [string]$j.versao -match '^\d+(\.\d+){1,3}$') {
            $titulo = if ($j.titulo) { [string]$j.titulo } else { [string]$j.nome }
            return @{ estado = 'bom'; nome = [string]$j.nome; titulo = $titulo; versao = [string]$j.versao; abrir = [string]$j.abrir }
        }
    } catch { }
    return @{ estado = 'ruim' }
}

function Pastas-Atalho { return @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs')) }
function Pasta-Antiga([string]$nome) { return "$([Environment]::GetFolderPath('MyDocuments'))\PROGRAMAS\$nome" }

# Onde o programa está neste PC, na mesma ordem do motor\instalar.ps1 dos programas: o atalho da Área de Trabalho, o do menu Iniciar e,
# sem eles, a pasta padrão. O instalador só aceita a pasta do atalho com o programa.json bom; aqui vale também a pasta estragada, se o
# atalho com o nome do programa chama um arquivo de dentro dela. Devolve @{ pasta ('' se não está); fora; antiga }
function Achar-Instalado($p) {
    $padrao = [IO.Path]::GetFullPath((Join-Path $Base $p.pasta)); $sh = $null   # GetFullPath também aqui: abre o nome curto do Windows (NOME~1)
    foreach ($dir in @(Pastas-Atalho)) {
        if (-not $dir) { continue }
        $lnk = Join-Path $dir "$($p.titulo).lnk"
        if (-not (Test-Path -LiteralPath $lnk)) { continue }
        try {
            if (-not $sh) { $sh = New-Object -ComObject WScript.Shell }
            $a = $sh.CreateShortcut($lnk); $wd = [string]$a.WorkingDirectory; $chama = "$($a.TargetPath) $($a.Arguments)"
            if (-not $wd) { continue }
            $wd = [IO.Path]::GetFullPath($wd)
            if ($wd -eq [IO.Path]::GetPathRoot($wd) -or -not (Test-Path -LiteralPath $wd -PathType Container)) { continue }
        } catch { continue }
        $wd = $wd.TrimEnd('\'); $j = Ler-Programa $wd
        $dele = if ($j.nome) { $j.nome -eq $p.nome } else { $chama.IndexOf("$wd\", [StringComparison]::OrdinalIgnoreCase) -ge 0 }
        if ($dele) { return @{ pasta = $wd; fora = $wd -ine $padrao; antiga = $wd -ieq (Pasta-Antiga $p.nome) } }
    }
    if (Test-Path -LiteralPath $padrao -PathType Container) { return @{ pasta = $padrao; fora = $false; antiga = $false } }
    return @{ pasta = ''; fora = $false; antiga = $false }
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
    $s = [ordered]@{ p = $p; instalada = $null; ultima = $null; estado = ''; precisa = $false; pasta = ''; fora = $false; antiga = $false; semJson = $false; defeito = $false }
    $onde = Achar-Instalado $p
    if ($onde.pasta) {
        $s.pasta = $onde.pasta; $s.fora = $onde.fora; $s.antiga = $onde.antiga
        $j = Ler-Programa $s.pasta; $bom = $j.estado -eq 'bom' -and $j.nome -eq $p.nome
        $s.instalada = if ($bom) { $j.versao } else { '?' }
        # com defeito: falta o programa.json (ou ele está estragado), ou falta o arquivo que abre o programa
        $s.semJson = -not $bom; $s.defeito = -not $bom -or ($j.abrir -and -not (Test-Path -LiteralPath (Join-Path $s.pasta $j.abrir)))
    }
    try { $s.ultima = Ultima-Versao $p.repo } catch { $s.estado = 'sem conexão com o GitHub'; return $s }
    if (-not $s.ultima) { $s.estado = 'ainda sem versão publicada'; return $s }
    if (-not $s.instalada) { $s.estado = 'não instalado'; $s.precisa = $true }
    elseif ($s.antiga) { $s.estado = 'na pasta antiga: use o número dele para mudar'; $s.precisa = $true }
    elseif ($s.defeito) { $s.estado = 'com defeito: use o R para recuperar'; $s.precisa = -not ($s.fora -and $s.semJson) }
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
        $cor = switch -Wildcard ($s.estado) { 'em dia' { 'Green' } 'versão nova*' { 'Yellow' } 'não instalado' { 'White' } 'com defeito*' { 'Red' } default { 'DarkGray' } }
        $inst = if ($s.instalada) { $s.instalada } else { '-' }
        $ult = if ($s.ultima) { $s.ultima -replace '^v', '' } else { '-' }
        Say ("  {0}. {1}" -f $i, $s.p.titulo) $cor
        Say ("     {0}" -f $s.p.descricao) 'DarkGray'
        Say ("     instalada: {0}   mais recente: {1}   ({2})" -f $inst, $ult, $s.estado) $cor
        if ($s.fora) { Say "     pasta: $($s.pasta)" 'DarkGray' }
        Say ''
    }
}

# Baixa a última versão, confere o SHA-256 e extrai. Devolve @{ zip; raiz (a pasta extraída, onde está o Instalar); cmd }
function Baixar-Pacote($s) {
    $p = $s.p
    $tag = $s.ultima
    $pasta = Join-Path $Temp "$($p.pasta)\$tag"
    $zip = Join-Path $pasta $p.zip
    $ext = Join-Path $pasta 'extraido'
    New-Item -ItemType Directory -Force -Path $pasta | Out-Null
    Say ''
    Say "  $($p.titulo) $($tag -replace '^v',''): baixando..." 'Cyan'
    if ($PastaTeste) {
        $de = Join-Path $PastaTeste "$($p.repo)\$tag\$($p.zip)"
        $sha = [IO.File]::ReadAllText("$de.sha256"); Copy-Item -LiteralPath $de $zip -Force
    } else {
        $baixar = "$Servidor/$($p.repo)/releases/download/$tag"
        $wc = Novo-WebClient
        $sha = $wc.DownloadString("$baixar/$($p.zip).sha256")
        $wc.DownloadFile("$baixar/$($p.zip)", $zip)
    }
    $hashEsperado = ($sha -split '\s+')[0].Trim().ToUpper()
    $hash = (Get-FileHash -Algorithm SHA256 -Path $zip).Hash.ToUpper()
    if ($hash -ne $hashEsperado) { throw "o arquivo baixado não confere com o SHA-256 da release (download incompleto ou alterado). Nada foi instalado." }
    Say '  Conferido (SHA-256). Extraindo...' 'Gray'
    if (Test-Path $ext) { $ext = Join-Path $pasta ("extraido_" + [DateTime]::Now.ToString('HHmmss')) }
    Expand-Archive -Path $zip -DestinationPath $ext -Force
    $cmd = Get-ChildItem -Path $ext -Filter 'Instalar*.cmd' -File | Select-Object -First 1
    if (-not $cmd) { $cmd = Get-ChildItem -Path $ext -Filter 'Instalar*.cmd' -File -Recurse | Select-Object -First 1 }
    if (-not $cmd) { throw "o zip não tem o 'Instalar $($p.titulo).cmd'." }
    return @{ zip = $zip; raiz = $cmd.DirectoryName; cmd = $cmd }
}
function Rodar-Instalador($cmd) {
    Say "  Rodando '$($cmd.Name)' (a mesma instalação de sempre)..." 'Gray'
    Say ''
    $pr = Start-Process -FilePath $env:ComSpec -ArgumentList '/c', ('"' + $cmd.FullName + '"') -WorkingDirectory $cmd.DirectoryName -NoNewWindow -Wait -PassThru
    if ($pr.ExitCode -ne 0) { throw "o instalador do programa terminou com erro (código $($pr.ExitCode))." }
}
function Instalar($s) {
    if (-not $s.ultima) { Say "  $($s.p.titulo): $($s.estado). Nada a fazer." 'DarkGray'; return $false }
    # em outra pasta e sem o programa.json bom: o instalador do programa não acharia essa pasta e faria uma segunda instalação, sem o login
    if ($s.semJson -and $s.fora -and -not $s.antiga) { Say "  $($s.p.titulo) está com defeito em $($s.pasta). Use o R para recuperar." 'Yellow'; return $false }
    $pk = Baixar-Pacote $s
    Rodar-Instalador $pk.cmd
    return $true
}

# ---------------------------------------------------------------- Recuperar (1.1.0)
# Para o programa que não abre mais, quase sempre porque o antivírus tirou arquivos dele: tira o que é do programa e instala de novo a
# versão mais recente. O login e os ajustes ficam. Tudo o que pode dar errado é conferido ANTES de remover; o que sai vai para a
# Lixeira do Windows, nunca apagado direto, e nenhum programa é encerrado.

# O que nunca sai, mesmo que um dia venha um item com este nome no pacote: os dados da pessoa e o que é só deste PC
$Guardados = @('perfil', 'contas', 'gravacoes', 'registro.txt', 'unidade.json', 'tema.txt', 'perfil.aberto.json', '_migrado_de.txt', '_atualizacao')
$EsperaTrava = 120   # segundos de espera por uma abertura ou atualização do programa que já tenha começado

function Motivo($e) { $x = $e.Exception; while ($x.InnerException) { $x = $x.InnerException }; return ([string]$x.Message -split "`r?`n")[0].Trim() }

# Os arquivos do zip (caminho a partir da raiz) e o SHA-256 de cada um. É a régua do Recuperar, antes e depois da troca. Vem do zip
# conferido, e não da pasta extraída, porque o antivírus também pode tirar arquivo da pasta extraída
function Ler-Zip([string]$zip) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $regua = @{}; $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($e in $z.Entries) {
            $n = $e.FullName -replace '/', '\'
            if ($n.EndsWith('\')) { continue }
            $st = $e.Open(); $h = [Security.Cryptography.SHA256]::Create()
            try { $regua[$n] = [BitConverter]::ToString($h.ComputeHash($st)) } finally { $h.Dispose(); $st.Dispose() }
        }
    } finally { $z.Dispose() }
    return $regua
}
function Resumo-Arquivo([string]$arq) {
    $st = [IO.File]::Open($arq, 'Open', 'Read', 'ReadWrite, Delete')
    try { $h = [Security.Cryptography.SHA256]::Create(); try { return [BitConverter]::ToString($h.ComputeHash($st)) } finally { $h.Dispose() } } finally { $st.Dispose() }
}
# Os arquivos de uma pasta, ou o próprio arquivo
function Arquivos-De([string]$c) {
    if (Test-Path -LiteralPath $c -PathType Container) { return @(Get-ChildItem -LiteralPath $c -Recurse -File -Force -ErrorAction Stop) }
    return @(Get-Item -LiteralPath $c -Force -ErrorAction Stop)
}
function Raiz-Item([string]$n) { return ($n -split '\\')[0] }
function Item-Guardado([string]$raiz) { return $raiz -in $Guardados -or $raiz -like '*.lnk' }

# Os arquivos da régua que faltam na pasta, ou que estão com outro conteúdo
function Conferir-Arquivos([string]$pasta, $regua) {
    foreach ($n in @($regua.Keys | Sort-Object)) {
        if (Item-Guardado (Raiz-Item $n)) { continue }
        $arq = Join-Path $pasta $n
        if (-not (Test-Path -LiteralPath $arq -PathType Leaf)) { "$n (não está lá)"; continue }
        try { if ((Resumo-Arquivo $arq) -ne $regua[$n]) { "$n (diferente)" } } catch { "$n (não deu para ler)" }
    }
}
function Lista-Curta($nomes, [int]$ate = 10) {
    $n = @($nomes); $t = @($n | Select-Object -First $ate) -join ', '
    if ($n.Count -gt $ate) { $t += " e mais $($n.Count - $ate)" }
    return $t
}

function Livre-NoDisco([string]$p) {
    try { $r = [IO.Path]::GetPathRoot($p); if ($r -notmatch '^[A-Za-z]:\\$') { return [long]::MaxValue }; return ([IO.DriveInfo]::new($r)).AvailableFreeSpace }
    catch { return [long]::MaxValue }
}
# Cabe na Lixeira? 'sim', 'nao' ou 'duvida' (igual ao desinstalar.ps1 do QueueFlow). O Windows apaga de vez, sem avisar, o que não cabe
# nela, ou tudo quando ela está desligada
function Cabe-Lixeira([string[]]$caminhos) {
    try {
        foreach ($k in 'HKCU:', 'HKLM:') { if ((Get-ItemProperty "$k\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer" -ErrorAction SilentlyContinue).NoRecycleFiles -eq 1) { return 'nao' } }
        $tam = [long]0
        foreach ($c in $caminhos) { foreach ($f in @(Arquivos-De $c)) { $tam += $f.Length } }
        $disco = [IO.Path]::GetPathRoot($caminhos[0]).TrimEnd('\')
        $vol = [string]@(Get-CimInstance Win32_Volume -Filter "DriveLetter='$disco'" -OperationTimeoutSec 20 -ErrorAction Stop)[0].DeviceID
        if ($vol -notmatch '\{[0-9a-fA-F-]+\}') { return 'duvida' }
        $l = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$($Matches[0])" -ErrorAction Stop
        if ([int]$l.NukeOnDelete -eq 1) { return 'nao' }
        if (-not $l.MaxCapacity) { return 'duvida' }
        if ($tam -lt [long]$l.MaxCapacity * 1MB) { return 'sim' }
        return 'nao'
    } catch { return 'duvida' }
}
# Manda para a Lixeira do Windows. $true só se saiu mesmo. Tenta duas vezes e para: não insiste contra o antivírus
function Mandar-Lixeira([string]$caminho) {
    Add-Type -AssemblyName Microsoft.VisualBasic
    for ($k = 1; $k -le 2; $k++) {
        $desistiu = $false
        try {
            if (Test-Path -LiteralPath $caminho -PathType Container) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($caminho, 'OnlyErrorDialogs', 'SendToRecycleBin') }
            else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($caminho, 'OnlyErrorDialogs', 'SendToRecycleBin') }
        } catch [OperationCanceledException] { $desistiu = $true } catch { }
        if (-not (Test-Path -LiteralPath $caminho)) { return $true }
        if ($desistiu) { return $false }
        if ($k -lt 2) { Start-Sleep -Seconds 2 }
    }
    return $false
}
# O primeiro arquivo que outro programa está segurando, ou ''. Olhar antes evita parar com metade do programa na Lixeira
function Arquivo-Preso([string[]]$caminhos) {
    foreach ($c in $caminhos) {
        foreach ($f in @(Arquivos-De $c)) {
            $livre = $false
            for ($k = 1; $k -le 4 -and -not $livre; $k++) {
                try { ([IO.File]::Open($f.FullName, 'Open', 'Read', 'None')).Dispose(); $livre = $true }
                catch { if (-not (Test-Path -LiteralPath $f.FullName)) { $livre = $true } else { Start-Sleep -Milliseconds 300 } }
            }
            if (-not $livre) { return $f.FullName }
        }
    }
    return ''
}

# O programa está aberto? Quem sabe é o motor\aberto.ps1 do pacote, já carregado por quem chama. Olha as mesmas pastas de login que o
# instalador do programa olha (só os nomes delas); na dúvida, o Test-ProgramaAberto responde que está aberto. Só é chamada antes de remover
function Esta-Aberto([string]$nome, [string]$pasta) {
    try {
        $perfis = @((Join-Path $env:LOCALAPPDATA "$nome\perfil"), (Join-Path $pasta 'perfil'))
        if (Get-Command Get-LoginsContas -CommandType Function -ErrorAction SilentlyContinue) { $perfis += @(foreach ($b in $perfis) { Get-LoginsContas $b }) }
        foreach ($f in $perfis) { if ($f -and (Test-ProgramaAberto $f)) { return $true } }
        return $false
    } catch { throw "não consegui conferir se o programa está aberto ($(Motivo $_)). Nada foi removido." }
}
# A trava do atalho (a mesma do motor\abrir.ps1 dos programas): com ela na mão, ninguém começa a abrir nem a atualizar o programa pelo
# atalho enquanto os arquivos saem. $null: outra abertura está com ela
function Pegar-Trava([string]$nome) {
    $fim = (Get-Date).AddSeconds($EsperaTrava); $avisou = $false
    while ($true) {
        $t = $null; $minha = $false
        try {
            $t = New-Object Threading.Mutex($false, "Local\$nome-abrindo")
            try { $minha = $t.WaitOne(0) } catch [Threading.AbandonedMutexException] { $minha = $true }
        } catch { }
        if ($minha) { return $t }
        if ($t) { $t.Dispose() }
        if ((Get-Date) -ge $fim) { return $null }
        if (-not $avisou) { $avisou = $true; Say '  O programa está abrindo ou se atualizando: espero ele terminar. Se houver um aviso dele na tela, aperte OK.' 'Yellow' }
        Start-Sleep -Milliseconds 500
    }
}
function Soltar-Trava($t) { if ($t) { try { $t.ReleaseMutex() } catch { }; $t.Dispose() } }

# Devolve 'recuperado' ou 'nada' (a pessoa desistiu, ou não havia o que fazer). Problema vira erro, e a frase diz se algo já tinha saído
function Recuperar($s) {
    $p = $s.p; $pasta = $s.pasta; $nada = 'Nada foi removido.'
    if ($s.antiga) { throw "ele ainda está na pasta antiga (Documentos\PROGRAMAS). Use o número dele no menu: a instalação leva tudo para a pasta nova. Se ele continuar lá, avise o responsável. $nada" }
    if (-not $pasta) { Say "  $($p.titulo) não está instalado neste PC. Para instalar, digite o número dele." 'Yellow'; return 'nada' }
    if (-not $s.ultima) { throw "não consegui ver a versão mais recente ($($s.estado)). $nada" }
    if (Test-Path -LiteralPath (Join-Path $pasta '.git')) { throw "o atalho aponta para uma pasta de desenvolvimento ($pasta). $nada" }

    # o instalador dos programas não acha pasta com estes sinais no nome, e instalaria em outra
    if ($pasta -match '[\[\]`]') { throw "a pasta do programa tem colchete ou crase no nome ($pasta), e o instalador não a encontraria. Avise o responsável. $nada" }

    Say ''
    Say "  Recuperar $($p.titulo), em $pasta" 'Cyan'
    Say '  Sai, para a Lixeira: só o programa. Fica: o login, a unidade, o tema, o registro, as gravações e os atalhos.' 'White'
    if ((Read-Host '  Recuperar agora? (S ou N)') -notmatch '^\s*s(im)?\s*$') { Say '  Está bem: nada foi feito.' 'Gray'; return 'nada' }

    # 1. o pacote: baixado, conferido e inteiro. Até o passo 4, qualquer problema para aqui, com o programa como estava
    try { $pk = Baixar-Pacote $s; $regua = Ler-Zip $pk.zip } catch { throw "$(Motivo $_) $nada" }
    $faltam = @(Conferir-Arquivos $pk.raiz $regua)
    if ($faltam.Count) { throw "o pacote que acabei de extrair está sem $($faltam.Count) arquivo(s): $(Lista-Curta $faltam). O antivírus pode ter tirado. Avise o responsável. $nada" }
    $novo = Ler-Programa $pk.raiz
    # o instalador do programa procura a pasta pelo nome e pelo título do pacote: os da lista têm de ser os mesmos
    if ($novo.estado -ne 'bom' -or $novo.nome -ne $p.nome -or $novo.titulo -ne $p.titulo -or $p.pasta -ne $p.nome) { throw "o pacote não combina com a lista de programas. Avise o responsável. $nada" }

    # 2. o que está instalado
    $atual = Ler-Programa $pasta
    if ($atual.estado -eq 'preso') { throw "outro programa está segurando o programa.json. Feche os outros programas, ou reinicie o PC, e tente de novo. $nada" }
    $jsonBom = $atual.estado -eq 'bom' -and $atual.nome -eq $p.nome
    if ($jsonBom -and [version]$atual.versao -gt [version]$novo.versao) { throw "está instalada a versão $($atual.versao), mais nova que a última publicada ($($novo.versao)). O instalador não troca por uma mais antiga, e o programa ficaria sem nada. Avise o responsável. $nada" }
    # O motor sai primeiro: se ele não sair, nada mais saiu. A _versao_anterior é a última
    $itens = @($regua.Keys | ForEach-Object { Raiz-Item $_ } | Sort-Object -Unique | Where-Object { $_ -ne 'programa.json' -and $_ -ne '_versao_anterior' -and -not (Item-Guardado $_) })
    $itens = @(@($itens | Where-Object { $_ -eq 'motor' }) + @($itens | Where-Object { $_ -ne 'motor' }) + '_versao_anterior' | Where-Object { Test-Path -LiteralPath (Join-Path $pasta $_) })
    # O programa.json bom fica até o instalador rodar: é por ele, junto com o atalho, que o instalador acha a pasta em outro disco. O que
    # falta ou não dá para ler é trocado pelo do pacote (passo 4)
    $jsonSai = -not $jsonBom -and $atual.estado -ne 'falta'
    $caminhos = @(@($itens) + @(if ($jsonSai) { 'programa.json' }) | ForEach-Object { Join-Path $pasta $_ })

    # Sem espaço, o instalador do programa pede outro disco, e o login ficaria para trás. A conta é a mesma dele, com uma folga
    $precisa = [math]::Max(200MB, 3 * [long](Get-ChildItem -LiteralPath $pk.raiz -Recurse -File | Measure-Object Length -Sum).Sum) + 50MB
    if ((Livre-NoDisco $pasta) -lt $precisa) { throw ('falta espaço no disco {0}: libere pelo menos {1:N0} MB e tente de novo. {2}' -f [IO.Path]::GetPathRoot($pasta), ($precisa / 1MB), $nada) }
    if ($caminhos.Count -and (Cabe-Lixeira $caminhos) -ne 'sim') { throw "o programa não cabe na Lixeira deste PC, ela está desligada, ou o Windows não disse se cabe. Sem essa certeza, ele poderia apagar tudo de vez. Confira a Lixeira (botão direito nela, Propriedades: ligada e com espaço), clique em OK e tente de novo. $nada" }

    # 3. o programa fechado, e ninguém abrindo. Nunca encerra nada: pede para a pessoa fechar
    try { . (Join-Path $pk.raiz 'motor\aberto.ps1') } catch { throw "não consegui conferir se o programa está aberto ($(Motivo $_)). $nada" }
    if (-not (Get-Command Test-ProgramaAberto -CommandType Function -ErrorAction SilentlyContinue)) { throw "não consegui conferir se o programa está aberto. $nada" }
    while ($true) {
        while (Esta-Aberto $p.nome $pasta) {
            Say "  $($p.titulo) está aberto. Feche a janela dele (e algum aviso dele que tenha ficado na tela)." 'Yellow'
            Say '  Se não achar a janela, salve o que estiver aberto nos outros programas, reinicie o PC e tente de novo.' 'Yellow'
            if ((Read-Host '  Enter para conferir de novo, ou N para desistir') -match '^\s*n') { Say "  Está bem. $nada" 'Gray'; return 'nada' }
        }
        $trava = Pegar-Trava $p.nome
        if (-not $trava) { throw "o programa está abrindo ou se atualizando há muito tempo. Espere terminar, ou reinicie o PC, e tente de novo. $nada" }
        try { $abriu = Esta-Aberto $p.nome $pasta } catch { Soltar-Trava $trava; throw }
        if (-not $abriu) { break }
        Soltar-Trava $trava   # abriu enquanto a pessoa lia a tela: volta a pedir
    }

    # 4. daqui para baixo os arquivos saem
    $saiu = @()
    try {
        # a pessoa pode ter levado minutos para fechar o programa: o pacote ainda está inteiro?
        $faltam = @(Conferir-Arquivos $pk.raiz $regua)
        if ($faltam.Count) { throw "o pacote extraído perdeu $($faltam.Count) arquivo(s) agora há pouco: $(Lista-Curta $faltam). O antivírus pode ter tirado. Avise o responsável. $nada" }
        try { $preso = Arquivo-Preso $caminhos } catch { throw "não consegui olhar os arquivos do programa ($(Motivo $_)). Reinicie o PC e tente de novo. $nada" }
        if ($preso) { throw "outro programa, talvez o antivírus, está segurando $preso. Feche os outros programas, ou reinicie o PC, e tente de novo. $nada" }
        Say '  Mandando a versão antiga para a Lixeira...' 'Gray'
        foreach ($c in $caminhos) {
            $foi = try { Mandar-Lixeira $c } catch { $false }
            if ($foi) { $saiu += Split-Path -Leaf $c; continue }
            $ficou = @($caminhos | Where-Object { try { Test-Path -LiteralPath $_ } catch { $true } } | ForEach-Object { Split-Path -Leaf $_ })
            $jaFoi = if ($saiu.Count) { $saiu -join ', ' } else { 'nenhum item inteiro' }
            throw "a Lixeira não aceitou o item $(Split-Path -Leaf $c), e parei. Já foi para a Lixeira: $jaFoi. Ficou em ${pasta}: $($ficou -join ', '). O login e os ajustes não foram tocados. Reinicie o PC e use o R de novo. Se repetir, avise o responsável."
        }
    } finally { Soltar-Trava $trava }   # o instalador do programa pega a trava ele mesmo

    # 5. o instalador do programa, como na instalação de sempre
    $depois = 'A versão antiga já está na Lixeira, e o login e os ajustes continuam em {0}. Veja se o antivírus deu alerta. Se não deu, use o R de novo; se deu, avise o responsável.' -f $pasta
    try {
        if (-not $jsonBom) { Copy-Item -LiteralPath (Join-Path $pk.raiz 'programa.json') (Join-Path $pasta 'programa.json') -Force }
        Rodar-Instalador $pk.cmd
    } catch { throw "a instalação não terminou: $(Motivo $_) $depois" }

    # 6. só diz "recuperado" com todos os arquivos do pacote no lugar
    $onde = (Achar-Instalado $p).pasta
    if (-not $onde) { $onde = $pasta }
    if ($onde -ine $pasta) { throw "NÃO está recuperado: o instalador pôs o programa em outra pasta ($onde), sem o login e os ajustes, que continuam em $pasta. Avise o responsável." }
    $faltam = @(Conferir-Arquivos $onde $regua)
    if ($faltam.Count) { throw "NÃO está recuperado: $($faltam.Count) de $($regua.Count) arquivos faltam ou estão diferentes em ${onde}: $(Lista-Curta $faltam). O antivírus pode ter tirado. $depois" }
    Say "  Recuperado: $($p.titulo) $($novo.versao), com os $($regua.Count) arquivos no lugar, em $onde." 'Green'
    return 'recuperado'
}

# ---------------------------------------------------------------- início
if ($SoFuncoes) { return }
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
    Say '  R para recuperar um programa que não abre (instala de novo; o login e os ajustes ficam),' 'White'
    Say '  A para atualizar a lista, ou S para sair.' 'White'
    $op = (Read-Host '  Opção').Trim().ToUpper()
    if ($op -in @('S', '')) { break }
    if ($op -eq 'A') { continue }
    $alvo = @()
    if ($op -match '^R\s*(\d*)$') {
        $n = $Matches[1]
        if (-not $n) { $n = (Read-Host '  Número do programa para recuperar').Trim() }
        if ($n -notmatch '^\d{1,3}$' -or [int]$n -lt 1 -or [int]$n -gt $sits.Count) { Say '  Número não reconhecido.' 'Yellow'; Start-Sleep -Seconds 2; continue }
        $s = $sits[[int]$n - 1]
        try { [void](Recuperar $s) } catch { Say "  ERRO em $($s.p.titulo): $($_.Exception.Message)" 'Red' }
        Read-Host '  Enter para voltar ao menu'
        continue
    }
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
