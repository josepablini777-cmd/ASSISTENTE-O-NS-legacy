# Diagnóstico de c00lgui. Uso (desde la carpeta del proyecto):
#   powershell -NoProfile -ExecutionPolicy Bypass -File pruebas\diagnostico.ps1          -> revisión del código y de los diálogos (segundos)
#   powershell -NoProfile -ExecutionPolicy Bypass -File pruebas\diagnostico.ps1 -Skins   -> además abre el panel FUERA de la pantalla y pasa por todas las skins (~3 min)
# No cambia nada del proyecto: la prueba de skins guarda y devuelve skin.txt, ajustes.txt y botones.txt y borra _prueba.ps1.
param([switch]$Skins)
$ErrorActionPreference = 'Stop'
$R = Split-Path $PSScriptRoot
$ps1 = Join-Path $R 'c00lgui.ps1'
$Sal = Join-Path $env:TEMP 'c00lgui_diagnostico'
[void](New-Item -ItemType Directory -Force $Sal)

function Titulo($t) { ''; "== $t ==" }

# ---------- 1. el archivo ----------
Titulo 'ARCHIVO'
$b = [IO.File]::ReadAllBytes($ps1)
$bom = $b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF
$lf = 0; $crlf = 0; for ($i = 0; $i -lt $b.Length; $i++) { if ($b[$i] -eq 10) { $lf++; if ($i -gt 0 -and $b[$i - 1] -eq 13) { $crlf++ } } }
"líneas: $lf   BOM: $(if ($bom) { 'sí (bien)' } else { 'NO (rompe tildes)' })   CRLF: $(if ($crlf -eq $lf) { 'todas (bien)' } else { "FALTAN $($lf - $crlf)" })"

# ---------- 2. sintaxis y funciones ----------
Titulo 'CÓDIGO'
$tok = $null; $err = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($ps1, [ref]$tok, [ref]$err)
"errores de sintaxis: $($err.Count)"; $err | Select-Object -First 5 | ForEach-Object { "  l.$($_.Extent.StartLineNumber): $($_.Message)" }
$funcs = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
"funciones: $($funcs.Count)"
$dup = @($funcs | Group-Object { $_.Name.ToLower() } | Where-Object Count -gt 1)
"funciones repetidas (la segunda pisa a la primera): $($dup.Count)"; $dup | ForEach-Object { "  $($_.Name): líneas " + (($_.Group | ForEach-Object { $_.Extent.StartLineNumber }) -join ', ') }
$usadas = @{}
$ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $c = $_.GetCommandName(); if ($c) { $usadas[$c.ToLower()] = $true } }
$texto = [IO.File]::ReadAllText($ps1)
$sinUso = @($funcs | Where-Object { -not $usadas[$_.Name.ToLower()] -and ([regex]::Matches($texto, [regex]::Escape($_.Name), 'IgnoreCase')).Count -le 1 })
"funciones que nadie usa: $($sinUso.Count)"; $sinUso | ForEach-Object { "  $($_.Name) (l.$($_.Extent.StartLineNumber))" }
"funciones más largas:"; $funcs | Sort-Object { $_.Extent.EndLineNumber - $_.Extent.StartLineNumber } -Descending | Select-Object -First 5 | ForEach-Object { "  {0}: {1} líneas" -f $_.Name, ($_.Extent.EndLineNumber - $_.Extent.StartLineNumber + 1) }
$vacios = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CatchClauseAst] -and $n.Body.Statements.Count -eq 0 }, $true)).Count
"catch vacíos (errores que se callan): $vacios"

# ---------- 3. diálogos ----------
Titulo 'DIÁLOGOS'
$dir = Join-Path $R 'dialogos'
$json = @{}; $rotos = 0
foreach ($f in Get-ChildItem $dir -Filter *.json) {
    try { $json[$f.BaseName] = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json } catch { $rotos++; "  JSON ROTO: $($f.Name): $($_.Exception.Message)" }
}
"archivos: $($json.Count)   rotos: $rotos"
if ($json['_charlas']) { "charlas: $(@($json['_charlas'].charlas).Count)" }
# sin opiniones cruzadas a propósito (ver CLAUDE.md) + archivadas
$aparte = @('Ellie', 'Mathew', 'Silix y Pendeja', 'Todd Howard')
$arch = Join-Path $R 'archivadas.txt'
if (Test-Path $arch) { $aparte += @(Get-Content $arch -Encoding UTF8 | Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object { $_.Trim() }) }
$activas = @($json.Keys | Where-Object { $_ -ne '_charlas' -and $_ -notin $aparte } | Sort-Object)
foreach ($s in $activas) {
    $op = $json[$s].Opina; $tiene = @(); if ($op) { $tiene = @($op.PSObject.Properties | Where-Object { @($_.Value).Count -gt 0 } | ForEach-Object { $_.Name }) }
    $falta = @($activas | Where-Object { $_ -ne $s -and $_ -notin $tiene })
    if ($falta.Count) { "  $s no opina de $($falta.Count): $($falta -join ', ')" }
}

# ---------- 4. archivos de las skins ----------
Titulo 'SKINS (archivos)'
$low = $texto.ToLower()
$todos = @(Get-ChildItem (Join-Path $R 'skins') -Recurse -File)
"archivos: $($todos.Count)   peso: {0:0.0} MB" -f (($todos | Measure-Object Length -Sum).Sum / 1MB)
# los fotogramas numerados y los que se cargan por patrón (voces, oleadas, portadas...) no salen por su nombre
$nadie = @($todos | Where-Object { $_.Name -notmatch '^\d+\.(jpg|png)$' -and -not $low.Contains($_.Name.ToLower()) -and -not $low.Contains($_.BaseName.ToLower()) -and $_.BaseName -notmatch '\d$' -and $_.Name -notmatch '_(oleada|nombre)\.png$' })
"sin mencionar en el código (revisar a mano, pueden cargarse por patrón): $($nadie.Count)"
$nadie | Sort-Object Length -Descending | Select-Object -First 10 | ForEach-Object { "  {0,6:0.00} MB  {1}" -f ($_.Length / 1MB), $_.FullName.Substring($R.Length + 1) }

if (-not $Skins) { ''; 'Para probar todas las skins de verdad: añade -Skins'; return }

# ---------- 5. todas las skins, fuera de la pantalla ----------
Titulo 'TODAS LAS SKINS (panel fuera de la pantalla)'
$cola = @'

$S = '__SAL__'
function Mostrar-Aviso { Arranque }
$script:aj.Guia = $true; $script:aj.Sonido = $false; $script:aj.Intros = $false
$script:pLog = New-Object System.Collections.ArrayList
function P($t) { [void]$script:pLog.Add($t); $script:pLog | Out-File (Join-Path $S 'vivo.txt') -Encoding utf8 }
function Decir($texto, $cara) { $script:dichos++ }
# OJO: nada de $script:fase (es la fase de las animaciones del panel): aquí $script:pfase
$script:lista = @($Skins.Keys); $script:pi = -1; $script:pfase = 0; $script:espera = 0; $script:errAntes = 0; $script:dichos = 0
$pt = New-Object System.Windows.Forms.Timer; $pt.Interval = 150
$pt.Add_Tick({
    try {
        $form.Location = New-Object System.Drawing.Point(-5000, 100)
        foreach ($v in @($script:vDsc, $script:vMus, $script:vTal, $script:vEdi)) { if ($v -and -not $v.IsDisposed) { $v.Location = New-Object System.Drawing.Point(-5000, 600) } }
        $ahora = [Environment]::TickCount
        if ($ahora - $script:t0 -lt 4000 -or $ahora -lt $script:espera -or $script:transicion -or $script:glitching) { return }
        if ($script:pfase -eq 0) {
            $script:pi++
            if ($script:pi -ge $script:lista.Count) { $script:pfase = 9; return }
            $n = $script:lista[$script:pi]; $script:errAntes = $Error.Count
            $sw = [Diagnostics.Stopwatch]::StartNew(); $prev = $script:skinNombre; $script:skinNombre = $n; Construir-UI; Efecto-Entrada $prev
            $script:tCons = $sw.ElapsedMilliseconds; $script:pfase = 1; $script:espera = $ahora + 1500; return
        }
        $n = $script:lista[$script:pi]
        if ($script:pfase -eq 1) {
            $b = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
            $sw = [Diagnostics.Stopwatch]::StartNew(); $form.DrawToBitmap($b, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height))); $script:tPin = $sw.ElapsedMilliseconds
            $b.Save((Join-Path $S ("skin_{0:00}.png" -f $script:pi))); $b.Dispose()
            foreach ($id in @($script:actorIds)) { try { Clic-Actor $id } catch { P "    ! clic $id : $_" } }
            $script:pfase = 2; $script:espera = $ahora + 1200; return
        }
        if ($script:pfase -eq 2) { if (-not (Es-Archivada $n)) { try { Iniciar-Discusion } catch { P "    ! discusión: $_" } }; $script:pfase = 3; $script:espera = $ahora + 1800; return }
        if ($script:pfase -eq 3) {
            try { Cerrar-Invitado } catch {}
            $nuevos = @($Error | Select-Object -First ($Error.Count - $script:errAntes))
            P ("  {0,-24} montar={1,4} ms  pintar={2,4} ms  errores={3}  memoria={4} MB" -f $n, $script:tCons, $script:tPin, $nuevos.Count, [Math]::Round((Get-Process -Id $PID).WorkingSet64 / 1MB))
            foreach ($x in ($nuevos | Select-Object -First 3)) { P "    ! $x :: l.$($x.InvocationInfo.ScriptLineNumber)" }
            $script:pfase = 0; return
        }
        if ($script:pfase -eq 9) {
            $script:errAntes = $Error.Count
            foreach ($a in @('descargador', 'musica', 'taller', 'editor')) { Lanzar @{ Nombre = $a; Abrir = "c00lgui:$a" } }
            $script:pfase = 10; $script:espera = $ahora + 2500; return
        }
        if ($script:pfase -eq 10) {
            $nuevos = @($Error | Select-Object -First ($Error.Count - $script:errAntes))
            P "  herramientas (descargador, música, taller, editor): errores=$($nuevos.Count)"
            foreach ($x in ($nuevos | Select-Object -First 5)) { P "    ! $x :: l.$($x.InvocationInfo.ScriptLineNumber)" }
            P "  frases dichas: $($script:dichos)   errores en total: $($Error.Count)"
            P 'FIN'; $pt.Stop(); $form.Close()
        }
    } catch { P "    ! ERROR de la prueba: $_ (l.$($_.InvocationInfo.ScriptLineNumber))"; $script:pfase = 3 }
})
$form.Add_Shown({ $script:t0 = [Environment]::TickCount; $pt.Start() })
$form.Location = New-Object System.Drawing.Point(-5000, 100)
[void]$form.ShowDialog()
'@
$fuente = [IO.File]::ReadAllText($ps1)
$k = $fuente.LastIndexOf('[void]$form.ShowDialog()')
$prueba = Join-Path $R '_prueba.ps1'
$guardados = @{}
foreach ($a in @('skin.txt', 'ajustes.txt', 'botones.txt')) { $p = Join-Path $R $a; if (Test-Path $p) { $guardados[$a] = [IO.File]::ReadAllBytes($p) } }
try {
    Remove-Item (Join-Path $Sal '*') -ErrorAction SilentlyContinue
    [IO.File]::WriteAllText($prueba, ($fuente.Substring(0, $k) + $cola.Replace('__SAL__', $Sal)).Replace("`r`n", "`n").Replace("`n", "`r`n"), (New-Object System.Text.UTF8Encoding($true)))
    $p = Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$prueba`"" -PassThru -WindowStyle Hidden
    if (-not $p.WaitForExit(480000)) { Stop-Process -Id $p.Id -Force; '  (se pasó de 8 minutos: parado)' }
    Get-Content (Join-Path $Sal 'vivo.txt') -ErrorAction SilentlyContinue
    "  capturas: $Sal\skin_NN.png"
} finally {
    Remove-Item $prueba -ErrorAction SilentlyContinue
    foreach ($a in $guardados.Keys) { [IO.File]::WriteAllBytes((Join-Path $R $a), $guardados[$a]) }
}
