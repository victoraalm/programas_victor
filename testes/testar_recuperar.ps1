# Teste do Recuperar (motor\instalador.ps1), com programas de mentira e sem nenhum download. Fica fora do zip publicado.
# Roda os instaladores de verdade dos programas (motor\instalar.ps1 de cada um) contra pastas, atalhos, login e Lixeira de mentira:
# tudo mora na pasta -Trabalho, e o teste para antes de começar se sobrar no motor alguma chamada às pastas da pessoa. É um processo só;
# os dois casos que saem dele (-CmdDeVerdade e -LixeiraDeVerdade) só rodam se forem pedidos.
# -Motores: uma pasta com CentralArmazem\motor e QueueFlow\motor (aberto.ps1, atalhos.ps1, instalar.ps1 e, no QueueFlow, troca.ps1),
# tirados do zip publicado de cada programa. Rodar com powershell -File, nunca dentro de uma janela em uso (o teste troca o LOCALAPPDATA).
param(
    [Parameter(Mandatory)][string]$Motores,
    [Parameter(Mandatory)][string]$Trabalho,   # pasta nova: o teste cria e não apaga
    [string]$So,                               # só os casos com este texto no nome
    [switch]$CmdDeVerdade,                     # mais um caso por programa: o Instalar .cmd num processo à parte, como no uso normal
    [switch]$LixeiraDeVerdade                  # mais um caso: uma pasta de mentira, de poucos bytes, vai para a Lixeira do Windows
)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
if (Test-Path -LiteralPath $Trabalho) { throw 'a pasta de trabalho já existe: dê o nome de uma pasta nova' }
$raizTeste = (New-Item -ItemType Directory $Trabalho).FullName
$Motores = (Get-Item -LiteralPath $Motores).FullName
$servidorTeste = Join-Path $raizTeste 'servidor'
$menuDeVerdade = Join-Path (Split-Path -Parent $PSScriptRoot) 'motor\instalador.ps1'
$meuAmbiente = @{ LOCALAPPDATA = $env:LOCALAPPDATA; TEMP = $env:TEMP; TMP = $env:TMP }
. $menuDeVerdade -SoFuncoes -PastaTeste $servidorTeste

# ---------------------------------------------------------------- no lugar do que é do PC
# O estado do caso fica numa variável global: o $script: de uma função chamada pelo instalar.ps1 é o do instalar.ps1
$global:TT = @{}
$daLixeira = ${function:Mandar-Lixeira}; $doCabe = ${function:Cabe-Lixeira}; $doRodar = ${function:Rodar-Instalador}
$global:TT_baixar = ${function:Baixar-Pacote}
$EsperaTrava = 1
function Escrever([string]$m) { [Console]::WriteLine($m) }
function Write-Host { param([Parameter(Position = 0)]$Object, $ForegroundColor) $global:TT.tela.Add([string]$Object) }
function Say([string]$m, [string]$c) { $global:TT.tela.Add($m) }
function Clear-Host { }
function Start-Sleep { param($Seconds, $Milliseconds) [Threading.Thread]::Sleep(20) }
function Read-Host {
    param([Parameter(Position = 0)]$Prompt)
    $global:TT.tela.Add("? $Prompt")
    if (-not $global:TT.respostas.Count) { throw "PERGUNTA SEM RESPOSTA: $Prompt" }
    $r = $global:TT.respostas.Dequeue()
    if ($r -is [scriptblock]) { return [string](& $r) }
    return [string]$r
}
function Abrir-DeMentira { param($FilePath, $ArgumentList, $WorkingDirectory, $WindowStyle, [switch]$NoNewWindow, [switch]$Wait, [switch]$PassThru) $global:TT.abriu.Add([string]$FilePath) }
${function:Start-Process} = ${function:Abrir-DeMentira}
function Pastas-Atalho { return @($env:TESTE_DESKTOP, $env:TESTE_MENU) }
function Pasta-Antiga([string]$nome) { return "$env:TESTE_DOCS\PROGRAMAS\$nome" }
function Livre-NoDisco([string]$p) { return [long]$global:TT.livre }
function Cabe-Lixeira([string[]]$caminhos) { return $global:TT.cabe }
function Mandar-Lixeira([string]$caminho) {
    $n = Split-Path -Leaf $caminho
    if (Trava-Livre $global:TT.nome) { $global:TT.semTrava = $true }
    if ($n -eq $global:TT.recusa) { if ($global:TT.recusaComErro) { throw 'erro de mentira da Lixeira' }; return $false }
    $global:TT.lixo.Add($n)
    Move-Item -LiteralPath $caminho (Join-Path $global:TT.lixeira ('{0:00}_{1}' -f $global:TT.lixo.Count, $n))
    return $true
}
function Baixar-Pacote($s) {
    $pk = & $global:TT_baixar $s; $global:TT.raizPacote = $pk.raiz
    if ($global:TT.tiraDoPacote) { Move-Item -LiteralPath (Join-Path $pk.raiz $global:TT.tiraDoPacote) (Join-Path $global:TT.caso 'tirado_do_pacote') }
    return $pk
}
function Rodar-Instalador($cmd) {
    $global:TT.rodou++
    $global:TT.travaLivre = Trava-Livre $global:TT.nome
    if ($global:TT.falha) { throw 'o instalador do programa terminou com erro (código 1).' }
    $global:LASTEXITCODE = 0
    $null = & (Join-Path $cmd.DirectoryName 'motor\instalar.ps1')
    if ($global:LASTEXITCODE) { throw "o instalador do programa terminou com erro (código $global:LASTEXITCODE)." }
    if ($global:TT.outraPasta) {   # como se a pessoa tivesse escolhido outro disco na janela do instalador
        Copy-Item $cmd.DirectoryName $global:TT.outraPasta -Recurse; Criar-Atalho $env:TESTE_DESKTOP $global:TT.outraPasta; Criar-Atalho $env:TESTE_MENU $global:TT.outraPasta
    }
    if ($global:TT.some) { Move-Item -LiteralPath (Join-Path $global:TT.pasta $global:TT.some) (Join-Path $global:TT.caso 'sumiu') }
}
# A trava do atalho, vista de outra linha de execução: quem já está com ela a pega de novo, e não serve para conferir
function Trava-Livre([string]$nome) {
    $ps = [PowerShell]::Create().AddScript({ param($n) $m = New-Object Threading.Mutex($false, $n); $r = $m.WaitOne(0); if ($r) { $m.ReleaseMutex() }; $m.Dispose(); $r }).AddArgument("Local\$nome-abrindo")
    try { return [bool]$ps.Invoke()[0] } finally { $ps.Dispose() }
}
function Segurar-Trava([string]$nome) {
    $ok = New-Object Threading.ManualResetEvent $false; $solta = New-Object Threading.ManualResetEvent $false
    $ps = [PowerShell]::Create().AddScript({ param($n, $ok, $solta) $m = New-Object Threading.Mutex($false, $n); $null = $m.WaitOne(); $null = $ok.Set(); $null = $solta.WaitOne(60000); $m.ReleaseMutex(); $m.Dispose() }).AddArgument("Local\$nome-abrindo").AddArgument($ok).AddArgument($solta)
    $h = $ps.BeginInvoke()
    if (-not $ok.WaitOne(10000)) { throw 'não consegui segurar a trava no teste' }
    return @{ ps = $ps; h = $h; solta = $solta }
}
function Largar-Trava($t) { $null = $t.solta.Set(); $null = $t.ps.EndInvoke($t.h); $t.ps.Dispose() }

# ---------------------------------------------------------------- os programas de mentira
$utf8 = New-Object Text.UTF8Encoding $true
function Gravar([string]$arq, [string]$texto) { $null = New-Item -ItemType Directory -Force (Split-Path -Parent $arq); [IO.File]::WriteAllText($arq, $texto, $utf8) }
$progs = @{
    CA = [pscustomobject]@{ nome = 'ProgTesteCA'; titulo = 'Prógrama Teste CA'; descricao = 'de mentira'; repo = 'teste/ca'; zip = 'ProgTesteCA.zip'; pasta = 'ProgTesteCA' }
    QF = [pscustomobject]@{ nome = 'ProgTesteQF'; titulo = 'ProgTesteQF'; descricao = 'de mentira'; repo = 'teste/qf'; zip = 'ProgTesteQF.zip'; pasta = 'ProgTesteQF' }
}
$doMotor = @{ CA = 'CentralArmazem'; QF = 'QueueFlow' }
# Um pacote: o motor de verdade (com as pastas da pessoa trocadas pelas do teste) e o resto de mentira
function Montar-Pacote([string]$tipo, [string]$versao, [string]$destino) {
    $p = $progs[$tipo]
    foreach ($n in @('aberto.ps1', 'atalhos.ps1', 'instalar.ps1') + @(if ($tipo -eq 'QF') { 'troca.ps1' })) {
        $t = [IO.File]::ReadAllText((Join-Path $Motores "$($doMotor[$tipo])\motor\$n"), [Text.Encoding]::UTF8)
        $t = $t.Replace("[Environment]::GetFolderPath('Desktop')", '$env:TESTE_DESKTOP').Replace("[Environment]::GetFolderPath('Programs')", '$env:TESTE_MENU').Replace("[Environment]::GetFolderPath('MyDocuments')", '$env:TESTE_DOCS')
        $t = $t.Replace('Local\QueueFlow-abrindo', "Local\$($p.nome)-abrindo").Replace('Local\CentralArmazem-abrindo', "Local\$($p.nome)-abrindo")
        if ($t -match 'GetFolderPath|QueueFlow-abrindo|CentralArmazem-abrindo') { throw "o $n de $tipo ainda usa as pastas ou a trava de verdade: o teste não começa" }
        Gravar (Join-Path $destino "motor\$n") $t
    }
    foreach ($n in 'motor\abrir.ps1', 'motor\iniciar.ps1', 'app\index.html', 'app\sub\tela.js', 'app\icone.ico') { Gravar (Join-Path $destino $n) "de mentira: $n, versão $versao" }
    Gravar (Join-Path $destino 'app\igual.txt') 'igual em todas as versões'
    if ($tipo -eq 'QF') { Gravar (Join-Path $destino 'ferramentas\com registro.bat') "rem versão $versao" }
    [IO.File]::WriteAllText((Join-Path $destino "$($p.nome).cmd"), "@echo %~dp0>`"%LOCALAPPDATA%\abriu.txt`"`r`n")
    [IO.File]::WriteAllText((Join-Path $destino "Instalar $($p.titulo).cmd"), "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0motor\instalar.ps1`"`r`n")
    $j = [ordered]@{ nome = $p.nome; descricao = $p.descricao; versao = $versao; abrir = 'motor/abrir.ps1'; icone = 'app/icone.ico' }
    if ($tipo -eq 'CA') { $j.titulo = $p.titulo }   # só o Central Armazém tem o título no programa.json
    Gravar (Join-Path $destino 'programa.json') ($j | ConvertTo-Json)
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
foreach ($tipo in 'CA', 'QF') {
    $p = $progs[$tipo]
    Montar-Pacote $tipo '1.0.0' (Join-Path $raizTeste "pacotes\$tipo\1.0.0")
    Montar-Pacote $tipo '1.2.0' (Join-Path $raizTeste "pacotes\$tipo\1.2.0")
    Montar-Pacote $tipo '1.2.0' (Join-Path $raizTeste "pacotes\$tipo\1.2.0-erro")
    Gravar (Join-Path $raizTeste "pacotes\$tipo\1.2.0-erro\motor\aberto.ps1") "function Test-ProgramaAberto { throw 'erro de mentira' }"
    foreach ($repo in $p.repo, "$($p.repo)-sha", "$($p.repo)-erro") {
        $dir = Join-Path $servidorTeste "$repo\v1.2.0"; $null = New-Item -ItemType Directory -Force $dir
        $zip = Join-Path $dir $p.zip
        [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $raizTeste "pacotes\$tipo\1.2.0$(if ($repo -like '*-erro') { '-erro' })"), $zip)
        $h = if ($repo -like '*-sha') { '0' * 64 } else { (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash }
        [IO.File]::WriteAllText("$zip.sha256", "$h  $($p.zip)`n"); [IO.File]::WriteAllText((Join-Path $servidorTeste "$repo\ultima.txt"), 'v1.2.0')
    }
}

# ---------------------------------------------------------------- cada caso começa do zero, numa pasta só dele
$numero = 0
function Novo-Estado([string]$tipo) {
    $script:numero++
    $caso = Join-Path $raizTeste ('casos\{0:000}' -f $script:numero)
    foreach ($d in 'local', 'temp', 'desktop', 'menu', 'docs', 'lixeira') { $null = New-Item -ItemType Directory -Force (Join-Path $caso $d) }
    $env:LOCALAPPDATA = "$caso\local"; $env:TEMP = "$caso\temp"; $env:TMP = "$caso\temp"
    $env:TESTE_DESKTOP = "$caso\desktop"; $env:TESTE_MENU = "$caso\menu"; $env:TESTE_DOCS = "$caso\docs"
    $script:Base = "$caso\local\PROGRAMAS_VICTOR"; $script:Temp = "$caso\temp\inst"
    $p = $progs[$tipo].PSObject.Copy()
    $global:TT = @{
        tipo = $tipo; p = $p; nome = $p.nome; caso = $caso; pasta = "$caso\local\PROGRAMAS_VICTOR\$($p.nome)"; lixeira = "$caso\lixeira"
        tela = New-Object Collections.Generic.List[string]; respostas = New-Object Collections.Queue; abriu = New-Object Collections.Generic.List[string]
        lixo = New-Object Collections.Generic.List[string]; erros = New-Object Collections.Generic.List[string]
        livre = 50GB; cabe = 'sim'; recusa = ''; falha = $false; some = ''; tiraDoPacote = ''; raizPacote = ''; recusaComErro = $false; semTrava = $false; outraPasta = ''; rodou = 0; travaLivre = $null; antes = $null; saida = $null; erro = ''
    }
}
function Conf($certo, [string]$oque) { if (-not $certo) { $global:TT.erros.Add($oque) } }
# Os dados da pessoa e o que é só deste PC: em todos os casos têm de terminar iguais
$DA_PESSOA = 'perfil', 'contas', 'gravacoes', 'registro.txt', 'unidade.json', 'tema.txt', 'perfil.aberto.json', '_migrado_de.txt', 'anotações da pessoa.txt', 'pasta da pessoa'
function Montar-Instalado([string]$versao = '1.0.0', [string]$pasta = $global:TT.pasta, [string[]]$sem = @(), [switch]$SoDaPessoa) {
    $global:TT.pasta = $pasta; $null = New-Item -ItemType Directory -Force $pasta
    if (-not $SoDaPessoa) {
        Copy-Item (Join-Path $raizTeste "pacotes\$($global:TT.tipo)\$(if ($versao -eq '1.2.0') { '1.2.0' } else { '1.0.0' })\*") $pasta -Recurse
        if ($versao -notin '1.0.0', '1.2.0') { $a = Join-Path $pasta 'programa.json'; Gravar $a ([IO.File]::ReadAllText($a).Replace('"1.0.0"', "`"$versao`"")) }
        Gravar (Join-Path $pasta 'app\so_da_velha.txt') 'só na versão antiga'
        Gravar (Join-Path $pasta '_versao_anterior\motor\abrir.ps1') 'de mentira: a anterior da anterior'
    }
    foreach ($n in 'perfil\Default\dados.bin', 'contas\0123456789ab\dados.bin', 'gravacoes\sap_1.json', 'registro.txt', 'unidade.json', 'tema.txt', '_migrado_de.txt', 'anotações da pessoa.txt', 'pasta da pessoa\nota.txt') { Gravar (Join-Path $pasta $n) "da pessoa: $n" }
    Gravar (Join-Path $pasta 'perfil.aberto.json') '{"porta":1,"edge":"ws://de-mentira"}'
    foreach ($n in $sem) { Move-Item -LiteralPath (Join-Path $pasta $n) (Join-Path $global:TT.caso ('fora_' + ($n -replace '[\\ ]', '_'))) }
}
function Criar-Atalho([string]$onde, [string]$pasta) {
    $a = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $onde "$($global:TT.p.titulo).lnk"))
    $a.TargetPath = Join-Path $pasta "$($global:TT.nome).cmd"; $a.WorkingDirectory = $pasta; $a.Save()
}
function Foto([string]$pasta, [switch]$DaPessoa) {
    $r = @{}; if (-not (Test-Path -LiteralPath $pasta)) { return $r }
    $corta = (Get-Item -LiteralPath $pasta -Force).FullName.TrimEnd('\').Length + 1
    foreach ($f in @(Get-ChildItem -LiteralPath $pasta -Recurse -File -Force)) {
        $n = $f.FullName.Substring($corta)
        if ($DaPessoa -and ($n -split '\\')[0] -notin $DA_PESSOA) { continue }
        $r[$n] = (Get-FileHash -Algorithm SHA256 -LiteralPath $f.FullName).Hash
    }
    return $r
}
function Diferencas($a, $b) { return @(@($a.Keys) + @($b.Keys) | Sort-Object -Unique | Where-Object { $a[$_] -ne $b[$_] }) }
function Executar([object[]]$respostas = @('S')) {
    $global:TT.tela.Clear(); $global:TT.respostas.Clear(); foreach ($r in $respostas) { $global:TT.respostas.Enqueue($r) }
    $global:TT.antes = Foto $global:TT.pasta; $global:TT.saida = $null; $global:TT.erro = ''; $global:TT.lixoAntes = $global:TT.lixo.Count; $global:TT.rodouAntes = $global:TT.rodou
    $global:TT.sit = Situacao $global:TT.p
    try { $global:TT.saida = @(Recuperar $global:TT.sit) } catch { $global:TT.erro = $_.Exception.Message }
}
function Conf-DaPessoa {
    $agora = Foto $global:TT.pasta -DaPessoa; $antes = @{}
    foreach ($k in $global:TT.antes.Keys) { if (($k -split '\\')[0] -in $DA_PESSOA) { $antes[$k] = $global:TT.antes[$k] } }
    Conf ($antes.Count -ge 10) "o teste montou só $($antes.Count) arquivos da pessoa"
    $d = Diferencas $antes $agora; Conf (-not $d.Count) "dados da pessoa mudaram: $($d -join ', ')"
}
function Conf-Recuperado {
    Conf (-not $global:TT.erro) "deu erro: $($global:TT.erro)"
    Conf (@($global:TT.saida).Count -eq 1 -and $global:TT.saida[0] -ceq 'recuperado') "devolveu '$($global:TT.saida -join '|')'"
    Conf (@($global:TT.tela | Where-Object { $_ -like '*Recuperado:*' }).Count -eq 1) 'a tela não disse "Recuperado"'
    Conf-DaPessoa
    $novo = Foto (Join-Path $raizTeste "pacotes\$($global:TT.tipo)\1.2.0"); $agora = Foto $global:TT.pasta
    $d = @($novo.Keys | Where-Object { $novo[$_] -ne $agora[$_] }); Conf (-not $d.Count) "arquivos do pacote faltando ou diferentes: $($d -join ', ')"
    Conf (-not $agora.ContainsKey('app\so_da_velha.txt')) 'sobrou arquivo da versão antiga'
    Conf ($global:TT.travaLivre) 'a trava do atalho não foi solta antes do instalador'
    Conf (-not $global:TT.semTrava) 'os arquivos saíram sem a trava do atalho na mão'
    Conf ($global:TT.rodou -eq $global:TT.rodouAntes + 1) "o instalador rodou $($global:TT.rodou - $global:TT.rodouAntes) vez(es)"
    $cmd = Join-Path $global:TT.pasta "$($global:TT.nome).cmd"
    Conf (@($global:TT.abriu | Where-Object { $_ -ieq $cmd }).Count -eq 1 -and $global:TT.abriu.Count -eq 1) "o programa aberto no fim não foi o recuperado: $($global:TT.abriu -join ', ')"
    # o que estava na pasta antes, e era do programa, está inteiro na Lixeira
    $lixo = Foto $global:TT.lixeira; $naLixeira = @{}; foreach ($k in $lixo.Keys) { $naLixeira[($k -replace '^\d\d_', '')] = $lixo[$k] }
    $era = @($global:TT.antes.Keys | Where-Object { $r = ($_ -split '\\')[0]; $r -notin $DA_PESSOA -and $r -ne 'programa.json' })
    $d = @($era | Where-Object { $naLixeira[$_] -ne $global:TT.antes[$_] }); Conf (-not $d.Count) "não foi inteiro para a Lixeira: $($d -join ', ')"
}
function Conf-NadaMudou([string]$frase, [switch]$SemErro) {
    $dito = if ($SemErro) { $global:TT.tela -join "`n" } else { $global:TT.erro }
    if ($SemErro) { Conf (-not $global:TT.erro) "deu erro: $($global:TT.erro)"; Conf (@($global:TT.saida).Count -eq 1 -and $global:TT.saida[0] -ceq 'nada') "devolveu '$($global:TT.saida -join '|')'" }
    else { Conf ($dito -like '*Nada foi removido*') "não disse que nada foi removido: '$dito'" }
    Conf ($dito -like "*$frase*") "não disse '$frase': '$dito'"
    Conf (-not @($global:TT.tela | Where-Object { $_ -like '*Recuperado:*' }).Count) 'disse "Recuperado" sem recuperar'
    $d = Diferencas $global:TT.antes (Foto $global:TT.pasta); Conf (-not $d.Count) "a pasta mudou: $($d -join ', ')"
    Conf ($global:TT.lixo.Count -eq $global:TT.lixoAntes) "foi para a Lixeira: $($global:TT.lixo -join ', ')"
    Conf ($global:TT.rodou -eq $global:TT.rodouAntes) 'o instalador do programa rodou'
    Conf (Trava-Livre $global:TT.nome) 'a trava do atalho ficou presa'
}
$certos = 0; $total = 0; $relogio = [Diagnostics.Stopwatch]::StartNew()
function Caso([string]$nome, [scriptblock]$fazer, [string[]]$tipos = @('CA', 'QF')) {
    foreach ($tipo in $tipos) {
        if ($So -and "$tipo $nome" -notlike "*$So*") { continue }
        Novo-Estado $tipo; $script:total++; $t0 = $relogio.Elapsed.TotalSeconds
        try { & $fazer } catch { $global:TT.erros.Add("o caso parou: $($_.Exception.Message) (linha $($_.InvocationInfo.ScriptLineNumber))") }
        $seg = '{0:N1} s' -f ($relogio.Elapsed.TotalSeconds - $t0)
        if (-not $global:TT.erros.Count) { $script:certos++; Escrever "  ok      $tipo  $nome ($seg)"; continue }
        Escrever "  FALHOU  $tipo  $nome ($seg)"
        foreach ($e in $global:TT.erros) { Escrever "            - $e" }
        foreach ($l in @($global:TT.tela | Select-Object -Last 12)) { Escrever "            tela: $l" }
    }
}

# ---------------------------------------------------------------- recupera
Caso 'pasta inteira, mesma versão' { Montar-Instalado '1.2.0'; Executar; Conf ($global:TT.sit.estado -eq 'em dia') "estado: $($global:TT.sit.estado)"; Conf-Recuperado }
Caso 'sem vários arquivos' {
    Montar-Instalado '1.0.0' -sem 'motor\abrir.ps1', 'motor\instalar.ps1', 'motor\aberto.ps1', 'app\index.html', "$($global:TT.nome).cmd"
    Executar; Conf ($global:TT.sit.estado -like 'com defeito*') "estado: $($global:TT.sit.estado)"; Conf-Recuperado
}
Caso 'sem a pasta motor' { Montar-Instalado '1.0.0' -sem 'motor'; Executar; Conf-Recuperado }
Caso 'sem programa.json' { Montar-Instalado '1.0.0' -sem 'programa.json'; Executar; Conf ($global:TT.sit.estado -like 'com defeito*') "estado: $($global:TT.sit.estado)"; Conf-Recuperado }
Caso 'programa.json estragado' {
    Montar-Instalado '1.0.0'; [IO.File]::WriteAllBytes((Join-Path $global:TT.pasta 'programa.json'), (New-Object byte[] 200))
    Executar; Conf-Recuperado; Conf ($global:TT.lixo -contains 'programa.json') 'o programa.json estragado não foi para a Lixeira'
}
Caso 'só sobraram os dados da pessoa' { Montar-Instalado -SoDaPessoa; Executar; Conf-Recuperado }
Caso 'em outro lugar, pelo atalho' {
    Montar-Instalado '1.0.0' "$($global:TT.caso)\outro disco\Meus programas\$($global:TT.nome)"; Criar-Atalho $env:TESTE_MENU $global:TT.pasta
    Executar; Conf ($global:TT.sit.fora) 'não viu que está em outra pasta'; Conf-Recuperado
    Conf (-not (Test-Path -LiteralPath (Join-Path $Base $global:TT.nome))) 'criou uma segunda instalação na pasta padrão'
}
Caso 'em outro lugar, sem programa.json' {
    Montar-Instalado '1.0.0' "$($global:TT.caso)\outro disco\$($global:TT.nome)" -sem 'programa.json'; Criar-Atalho $env:TESTE_DESKTOP $global:TT.pasta
    $s = Situacao $global:TT.p; Conf ($s.estado -like 'com defeito*' -and -not $s.precisa) "estado: $($s.estado)"
    Conf (-not (Instalar $s) -and -not $global:TT.rodou) 'o número do menu instalou por cima, em vez de mandar usar o R'
    Executar; Conf-Recuperado
    Conf (-not (Test-Path -LiteralPath (Join-Path $Base $global:TT.nome))) 'criou uma segunda instalação na pasta padrão'
}
Caso 'em outro lugar, só sem o abrir.ps1: o número também conserta' {
    Montar-Instalado '1.0.0' "$($global:TT.caso)\outro disco\$($global:TT.nome)" -sem 'motor\abrir.ps1'; Criar-Atalho $env:TESTE_DESKTOP $global:TT.pasta
    $global:TT.antes = Foto $global:TT.pasta
    $s = Situacao $global:TT.p; Conf ($s.estado -like 'com defeito*' -and $s.precisa) "estado: $($s.estado), precisa: $($s.precisa)"
    Conf ((Instalar $s) -eq $true) 'o número do menu não instalou'; $s = Situacao $global:TT.p; Conf ($s.estado -eq 'em dia') "depois: $($s.estado)"; Conf-DaPessoa
    Conf (-not (Test-Path -LiteralPath (Join-Path $Base $global:TT.nome))) 'criou uma segunda instalação na pasta padrão'
}
Caso 'aberto: espera a pessoa fechar' {
    Montar-Instalado '1.0.0'; $perfil = Join-Path $global:TT.pasta 'perfil'
    . (Join-Path $raizTeste "pacotes\$($global:TT.tipo)\1.2.0\motor\aberto.ps1")
    $ouvinte = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $ouvinte.Start(); $marca = New-MarcaMotor $perfil
    try {
        Gravar "$perfil.aberto.json" "{`"porta`":$($ouvinte.LocalEndpoint.Port),`"edge`":`"ws://de-mentira`"}"
        $global:TT.fechar = { Conf (-not $global:TT.lixo.Count) 'tirou arquivo com o programa aberto'; $ouvinte.Stop(); $marca.Dispose(); '' }
        Executar @('S', $global:TT.fechar)
        Conf (@($global:TT.tela | Where-Object { $_ -like '*está aberto*' }).Count -eq 1) 'não pediu para fechar'
        Conf-Recuperado
    } finally { $ouvinte.Stop(); $marca.Dispose() }
}

# ---------------------------------------------------------------- para antes de remover
Caso 'aberto: a pessoa desiste' {
    Montar-Instalado '1.0.0'; $perfil = Join-Path $global:TT.pasta 'perfil'
    . (Join-Path $raizTeste "pacotes\$($global:TT.tipo)\1.2.0\motor\aberto.ps1")
    $ouvinte = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $ouvinte.Start(); $marca = New-MarcaMotor $perfil
    try { Gravar "$perfil.aberto.json" "{`"porta`":$($ouvinte.LocalEndpoint.Port),`"edge`":`"ws://de-mentira`"}"; Executar @('S', 'N'); Conf-NadaMudou 'Nada foi removido' -SemErro }
    finally { $ouvinte.Stop(); $marca.Dispose() }
}
Caso 'pacote perde arquivo enquanto a pessoa fecha o programa' {
    Montar-Instalado '1.0.0'; $perfil = Join-Path $global:TT.pasta 'perfil'
    . (Join-Path $raizTeste "pacotes\$($global:TT.tipo)\1.2.0\motor\aberto.ps1")
    $ouvinte = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $ouvinte.Start(); $marca = New-MarcaMotor $perfil
    $fechar = { $ouvinte.Stop(); $marca.Dispose(); Move-Item -LiteralPath (Join-Path $global:TT.raizPacote 'motor\instalar.ps1') (Join-Path $global:TT.caso 'tirado'); '' }
    try { Gravar "$perfil.aberto.json" "{`"porta`":$($ouvinte.LocalEndpoint.Port),`"edge`":`"ws://de-mentira`"}"; Executar @('S', $fechar); Conf-NadaMudou 'agora há pouco' }
    finally { $ouvinte.Stop(); $marca.Dispose() }
}
Caso 'não dá para saber se está aberto' { $global:TT.p.repo += '-erro'; Montar-Instalado '1.0.0'; Executar; Conf-NadaMudou 'não consegui conferir se o programa está aberto' }
Caso 'pasta com colchetes no nome' {
    Montar-Instalado '1.0.0' "$($global:TT.caso)\normal\$($global:TT.nome)"; $para = "$($global:TT.caso)\disco [novo]"
    [IO.Directory]::Move("$($global:TT.caso)\normal", $para); $global:TT.pasta = "$para\$($global:TT.nome)"; Criar-Atalho $env:TESTE_DESKTOP $global:TT.pasta
    Executar @(); Conf-NadaMudou 'colchete'
}
Caso 'abrindo ou se atualizando' {
    Montar-Instalado '1.0.0'; $t = Segurar-Trava $global:TT.nome
    try { Executar } finally { Largar-Trava $t }
    Conf-NadaMudou 'abrindo ou se atualizando'
}
Caso 'versão instalada mais nova' { Montar-Instalado '9.0.0'; Executar; Conf-NadaMudou 'mais nova' }
Caso 'SHA errado' { $global:TT.p.repo += '-sha'; Montar-Instalado '1.0.0'; Executar; Conf-NadaMudou 'SHA-256' }
Caso 'sem versão publicada' { $global:TT.p.repo += '-nenhum'; Montar-Instalado '1.0.0'; Executar; Conf-NadaMudou 'versão mais recente' }
Caso 'antivírus tira arquivo do pacote extraído' { $global:TT.tiraDoPacote = 'motor\iniciar.ps1'; Montar-Instalado '1.0.0'; Executar; Conf-NadaMudou 'motor\iniciar.ps1' }
Caso 'Lixeira desligada, pequena ou sem resposta' { foreach ($c in 'nao', 'duvida') { $global:TT.cabe = $c; if ($c -eq 'nao') { Montar-Instalado '1.0.0' }; Executar; Conf-NadaMudou 'Confira a Lixeira' } }
Caso 'sem espaço no disco' { $global:TT.livre = 100MB; Montar-Instalado '1.0.0'; Executar; Conf-NadaMudou 'falta espaço' }
Caso 'arquivo preso por outro programa' {
    Montar-Instalado '1.0.0'; $global:TT.preso = $null
    $abre = { $global:TT.preso = [IO.File]::Open((Join-Path $global:TT.pasta 'app\index.html'), 'Open', 'Read', 'None'); 'S' }
    try { Executar @($abre) } finally { if ($global:TT.preso) { $global:TT.preso.Dispose() } }
    Conf-NadaMudou 'index.html'
}
Caso 'pasta de desenvolvimento' { Montar-Instalado '1.0.0' "$($global:TT.caso)\dev\$($global:TT.nome)"; Gravar (Join-Path $global:TT.pasta '.git') 'gitdir: de mentira'; Criar-Atalho $env:TESTE_DESKTOP $global:TT.pasta; Executar @(); Conf-NadaMudou 'pasta de desenvolvimento' }
Caso 'pasta antiga em Documentos' { Montar-Instalado '1.0.0' "$env:TESTE_DOCS\PROGRAMAS\$($global:TT.nome)"; Criar-Atalho $env:TESTE_DESKTOP $global:TT.pasta; Executar @(); Conf-NadaMudou 'pasta antiga' }
Caso 'a pessoa responde N' { Montar-Instalado '1.0.0'; Executar @('N'); Conf-NadaMudou 'nada foi feito' -SemErro }
Caso 'não instalado' { Executar @(); Conf (@($global:TT.saida) -contains 'nada' -and -not $global:TT.erro) "erro: $($global:TT.erro)"; Conf (-not (Test-Path -LiteralPath $global:TT.pasta)) 'criou a pasta' }

# ---------------------------------------------------------------- problema depois de remover
Caso 'Lixeira recusa a app; na 2ª vez aceita' {
    $global:TT.recusa = 'app'; Montar-Instalado '1.0.0'; Executar; $e = $global:TT.erro
    Conf ($e -like '*não aceitou o item app*' -and $e -like '*Já foi para a Lixeira: motor.*' -and $e -like '*Ficou em *app*_versao_anterior*') "frase: '$e'"
    Conf-DaPessoa; Conf (-not $global:TT.rodou) 'o instalador rodou'; Conf (Trava-Livre $global:TT.nome) 'a trava do atalho ficou presa'
    $d = @($global:TT.antes.Keys | Where-Object { $_ -like 'app\*' -and -not (Test-Path -LiteralPath (Join-Path $global:TT.pasta $_)) }); Conf (-not $d.Count) 'a app, que ficou, perdeu arquivo'
    $global:TT.recusa = ''; $antes = $global:TT.antes; Executar; $global:TT.antes = $antes; Conf-Recuperado
}
Caso 'Lixeira dá erro na app' {
    $global:TT.recusa = 'app'; $global:TT.recusaComErro = $true; Montar-Instalado '1.0.0'; Executar; $e = $global:TT.erro
    Conf ($e -like '*não aceitou o item app*' -and $e -like '*Já foi para a Lixeira: motor.*') "frase: '$e'"; Conf-DaPessoa; Conf (-not $global:TT.rodou) 'o instalador rodou'
}
Caso 'o instalador usa outra pasta' {
    $null = New-Item -ItemType Directory "$($global:TT.caso)\disco novo"; $global:TT.outraPasta = "$($global:TT.caso)\disco novo\$($global:TT.nome)"
    Montar-Instalado '1.0.0'; Executar; $e = $global:TT.erro
    Conf ($e -like '*NÃO está recuperado*' -and $e -like "*$($global:TT.outraPasta)*" -and $e -like "*continuam em $($global:TT.pasta).*") "frase: '$e'"
    Conf (-not @($global:TT.tela | Where-Object { $_ -like '*Recuperado:*' }).Count) 'disse "Recuperado" sem recuperar'; Conf-DaPessoa
}
Caso 'instalador falha depois da remoção; na 2ª vez instala' {
    foreach ($json in 'bom', 'falta') {
        if ($json -eq 'falta') { Novo-Estado $global:TT.tipo }
        $global:TT.falha = $true; Montar-Instalado '1.0.0' -sem @(if ($json -eq 'falta') { 'programa.json' }); Executar; $e = $global:TT.erro
        Conf ($e -like '*não terminou*' -and $e -like '*já está na Lixeira*' -and $e -like "*$($global:TT.pasta)*") "frase: '$e'"
        Conf (-not @($global:TT.tela | Where-Object { $_ -like '*Recuperado:*' }).Count) 'disse "Recuperado" sem recuperar'; Conf-DaPessoa
        $global:TT.falha = $false; $antes = $global:TT.antes; Executar; $global:TT.antes = $antes
        Conf ($global:TT.sit.estado -like 'com defeito*') "depois da falha o menu diz: $($global:TT.sit.estado)"; Conf-Recuperado
        if ($global:TT.erros.Count) { return }
    }
}
Caso 'arquivo some depois de instalar' {
    $global:TT.some = 'motor\iniciar.ps1'; Montar-Instalado '1.0.0'; Executar; $e = $global:TT.erro
    Conf ($e -like '*NÃO está recuperado: 1 de *' -and $e -like '*motor\iniciar.ps1*' -and $e -like '*antivírus*') "frase: '$e'"
    Conf (-not @($global:TT.tela | Where-Object { $_ -like '*Recuperado:*' }).Count) 'disse "Recuperado" sem recuperar'; Conf-DaPessoa
}

# ---------------------------------------------------------------- o que já existia continua igual
Caso 'instalar em PC novo e atualizar, como sempre' {
    $s = Situacao $global:TT.p; Conf ($s.estado -eq 'não instalado' -and $s.precisa) "estado: $($s.estado)"
    Conf ((Instalar $s) -eq $true) 'não instalou'; $s = Situacao $global:TT.p; Conf ($s.estado -eq 'em dia' -and $s.instalada -eq '1.2.0') "depois de instalar: $($s.estado)"
    if ($global:TT.erros.Count) { return }
    Novo-Estado $global:TT.tipo; Montar-Instalado '1.0.0'; $global:TT.antes = Foto $global:TT.pasta
    $s = Situacao $global:TT.p; Conf ($s.estado -eq 'versão nova disponível') "estado: $($s.estado)"
    Conf ((Instalar $s) -eq $true) 'não atualizou'; $s = Situacao $global:TT.p; Conf ($s.estado -eq 'em dia') "depois de atualizar: $($s.estado)"; Conf-DaPessoa
}

# O menu inteiro, com as funções dele e as respostas do teste. Só respostas que não removem nem instalam: aqui a Lixeira e o processo do
# instalador seriam os de verdade. Dos atalhos de verdade ele só pergunta se existem estes dois nomes de mentira
Caso 'menu: Listar, T, R2, R e número, número errado' {
    Montar-Instalado '1.2.0'; $ca = $global:TT.pasta; $global:TT.tipo = 'QF'; Montar-Instalado '1.2.0' (Join-Path $Base 'ProgTesteQF'); $qf = $global:TT.pasta
    $lista = Join-Path $global:TT.caso 'lista.json'; Gravar $lista (@{ programas = @($progs.CA, $progs.QF) } | ConvertTo-Json -Depth 4)
    $f1 = Foto $ca; $f2 = Foto $qf
    $l = @(& $menuDeVerdade -Listar -Lista $lista -PastaTeste $servidorTeste)
    Conf ($l.Count -eq 2 -and $l[0] -ceq 'Prógrama Teste CA | instalada=1.2.0 | mais recente=v1.2.0 | em dia' -and $l[1] -ceq 'ProgTesteQF | instalada=1.2.0 | mais recente=v1.2.0 | em dia') "Listar: $($l -join ' // ')"
    foreach ($r in 'T', '', 'r2', 'N', '', 'R', '1', 'n', '', 'R9', 'R', 'x', 'S') { $global:TT.respostas.Enqueue($r) }
    $null = & $menuDeVerdade -Lista $lista -PastaTeste $servidorTeste
    foreach ($x in @(@('*Todos já estão em dia*', 1), @("*Recuperar ProgTesteQF, em $qf*", 1), @("*Recuperar Prógrama Teste CA, em $ca*", 1), @('*Número não reconhecido*', 2), @('*nada foi feito*', 2))) {
        $v = @($global:TT.tela | Where-Object { $_ -like $x[0] }).Count; Conf ($v -eq $x[1]) "'$($x[0])' apareceu $v vez(es), e não $($x[1])"
    }
    Conf (-not $global:TT.respostas.Count) "sobraram $($global:TT.respostas.Count) respostas"
    Conf (-not (Diferencas $f1 (Foto $ca)) -and -not (Diferencas $f2 (Foto $qf))) 'o menu mexeu nas pastas'
} @('CA')

# ---------------------------------------------------------------- só quando pedidos: saem deste processo ou vão à Lixeira do Windows
if ($CmdDeVerdade) {
    ${function:Rodar-Instalador} = { param($cmd) $global:TT.rodou++; $global:TT.travaLivre = Trava-Livre $global:TT.nome; & $doRodar $cmd
        # o .cmd de mentira que o instalador abriu escreve a pasta dele
        $quem = Join-Path $env:LOCALAPPDATA 'abriu.txt'; for ($k = 0; $k -lt 50 -and -not (Test-Path -LiteralPath $quem); $k++) { [Threading.Thread]::Sleep(200) }
        [Threading.Thread]::Sleep(300); $global:TT.abriu.Add((Join-Path ([IO.File]::ReadAllText($quem).Trim()) "$($global:TT.nome).cmd"))
    }
    Remove-Item function:Start-Process
    Caso 'com o Instalar .cmd de verdade' { Montar-Instalado '1.0.0'; Executar; Conf-Recuperado }
}
if ($LixeiraDeVerdade) {
    Caso 'a Lixeira do Windows, com uma pasta de mentira' {
        $d = Join-Path $global:TT.caso 'teste do Recuperar'; Gravar (Join-Path $d 'pasta\a.txt') 'de mentira'; Gravar (Join-Path $d 'arquivo do teste do Recuperar.txt') 'de mentira'
        $cabe = & $doCabe @($d); Escrever "          a Lixeira deste PC respondeu: $cabe"
        if ($cabe -eq 'sim') { foreach ($c in (Join-Path $d 'arquivo do teste do Recuperar.txt'), $d) { Conf ((& $daLixeira $c) -eq $true -and -not (Test-Path -LiteralPath $c)) "não foi: $(Split-Path -Leaf $c)" } }
        else { Conf $false 'sem a certeza de que cabe: não mandei nada' }
    } @('CA')
}
Escrever ('{0} de {1} casos certos, em {2:N0} s' -f $certos, $total, $relogio.Elapsed.TotalSeconds)
foreach ($k in $meuAmbiente.Keys) { Set-Item "env:$k" $meuAmbiente[$k] }
if ($certos -ne $total -or -not $total) { exit 1 }
exit 0
