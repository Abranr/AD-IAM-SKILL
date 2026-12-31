<#
.SYNOPSIS
    Auditoria de SOLO LECTURA de Active Directory para planificar el hardening.

.DESCRIPTION
    Recolecta configuracion de dominio, cuentas privilegiadas, usuarios, equipos,
    politicas de contrasena, delegaciones, GPOs, SYSVOL y configuracion de los DCs.
    NO modifica ningun objeto ni configuracion.

    Genera en la carpeta de salida:
      - Resumen.html : informe ejecutivo para Gerencia (puntaje de riesgo, graficos,
        prioridades, hoja de ruta y anexo tecnico). Autonomo, sin conexion a Internet.
      - Hallazgos.csv : hallazgos priorizados por severidad
      - Un CSV por cada hallazgo con los objetos afectados
      - Inventario de usuarios, equipos, DCs y GPOs

    Requisitos:
      - Modulos RSAT ActiveDirectory y GroupPolicy
      - Ejecutar desde un equipo de administracion (no hace falta en un DC)
      - Recomendado: cuenta con lectura completa del dominio. Las comprobaciones
        remotas de los DCs (registro, servicios, parches) requieren WinRM y
        permisos de administrador; se pueden omitir con -SkipDCChecks.

.EXAMPLE
    .\Invoke-ADHardeningAudit.ps1
    .\Invoke-ADHardeningAudit.ps1 -OutputPath C:\Auditoria -InactiveDays 120 -SkipDCChecks
    .\Invoke-ADHardeningAudit.ps1 -Demo    # genera solo un Resumen.html de ejemplo, sin consultar AD

.NOTES
    Nombre   : Invoke-ADHardeningAudit
    Version  : 1.0.0
    Autor    : Juan Caicedo
    Licencia : MIT
    Proyecto : https://github.com/juanmanuelcaicedo/AD-Hardening-Audit
    Uso responsable: ejecutar solo en dominios propios o con autorizacion escrita.
#>
[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path (Get-Location) ("AD-Audit-" + (Get-Date -Format 'yyyyMMdd-HHmm'))),
    [int]$InactiveDays = 90,
    [switch]$SkipDCChecks,
    [switch]$Demo,
    # Archivo donde se acumula el puntaje y los conteos de cada ejecucion, para dibujar la
    # tendencia en el informe. Vive junto a la carpeta de auditorias (no dentro de cada una),
    # para que corridas sucesivas desde la misma ubicacion se comparen entre si.
    [string]$HistorialPath = (Join-Path (Split-Path -Parent $OutputPath) 'AD-Audit-Historial.json')
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $OutputPath | Out-Null
$findings = New-Object System.Collections.Generic.List[object]

# ---------------------------------------------------------------- Informe ejecutivo (HTML)
# El HTML usa entidades (&aacute;, &ntilde;...) para que el script siga siendo ASCII y
# Windows PowerShell 5.1 lo lea bien sin BOM. Graficos en SVG/CSS puros: sin dependencias.
$accentFixes = [ordered]@{
    '([a-z])cion\b' = '$1ci&oacute;n'; '([a-z])sion\b' = '$1si&oacute;n'
    '\b([Cc])ontrasena' = '$1ontrase&ntilde;a'; '\bdias\b' = 'd&iacute;as'
    '\bminimo\b' = 'm&iacute;nimo'; '\bunion\b' = 'uni&oacute;n'; '\bvacios\b' = 'vac&iacute;os'
    '\bespecifico\b' = 'espec&iacute;fico'; '\bpolitica' = 'pol&iacute;tica'; '\bcaracteristica' = 'caracter&iacute;stica'
    '\bestan\b' = 'est&aacute;n'; '\bultimos\b' = '&uacute;ltimos'; '\banonimas\b' = 'an&oacute;nimas'
    '\bseptimo\b' = 's&eacute;ptimo'; '\bhuerfano\b' = 'hu&eacute;rfano'; '\bunicamente\b' = '&uacute;nicamente'
    '\bmaquina\b' = 'm&aacute;quina'; '\blegitimo\b' = 'leg&iacute;timo'
}
# Codifica para HTML y restaura las tildes que el script (ASCII) no puede escribir directamente
function ConvertTo-HtmlText([string]$Text) {
    $out = [System.Net.WebUtility]::HtmlEncode($Text)
    foreach ($k in $accentFixes.Keys) { $out = $out -creplace $k, $accentFixes[$k] }
    $out
}

function New-ADExecutiveReport {
    param($Findings, $Stats, $Metrics, [string]$Path, [string]$HistorialPath)

    $sevKeys   = 'Critica', 'Alta', 'Media', 'Baja', 'Info'
    $sevOrder  = @{ Critica = 0; Alta = 1; Media = 2; Baja = 3; Info = 4 }
    $sevLabel  = @{ Critica = 'Cr&iacute;tica'; Alta = 'Alta'; Media = 'Media'; Baja = 'Baja'; Info = 'Informativa' }
    $sevColor  = @{ Critica = '#9f1239'; Alta = '#e11d48'; Media = '#f59e0b'; Baja = '#0ea5e9'; Info = '#94a3b8' }
    $sevWeight = @{ Critica = 20; Alta = 8; Media = 3; Baja = 1; Info = 0 }
    $catName = @{
        Dominio = 'Dominio'; Contrasenas = 'Contrase&ntilde;as'; Usuarios = 'Usuarios'; Kerberos = 'Kerberos'
        Privilegios = 'Privilegios'; Delegacion = 'Delegaci&oacute;n'; Equipos = 'Equipos'; LAPS = 'LAPS'
        Grupos = 'Grupos'; GPO = 'Directivas (GPO)'; SYSVOL = 'SYSVOL'; DCs = 'Controladores de dominio'
    }
    $catImpact = @{
        Dominio     = 'Afecta a la configuraci&oacute;n base del dominio: una debilidad aqu&iacute; impacta a toda la organizaci&oacute;n.'
        Contrasenas = 'Contrase&ntilde;as d&eacute;biles facilitan el acceso no autorizado por adivinaci&oacute;n o ataques masivos.'
        Usuarios    = 'Cuentas sin control son puertas de entrada que nadie vigila y que un atacante puede usar sin ser detectado.'
        Kerberos    = 'Permite que alguien con una cuenta b&aacute;sica de empleado obtenga y descifre contrase&ntilde;as de servicios.'
        Privilegios = 'Son las cuentas con control total: comprometer una equivale a perder el control de toda la red.'
        Delegacion  = 'Configuraciones que permiten suplantar a otros usuarios, incluidos los administradores.'
        Equipos     = 'Equipos olvidados o sin soporte acumulan vulnerabilidades sin parche, explotables por ransomware.'
        LAPS        = 'Si la contrase&ntilde;a de administrador local se repite, comprometer un equipo permite saltar a todos los dem&aacute;s.'
        Grupos      = 'Desorden administrativo que dificulta saber qui&eacute;n tiene acceso a qu&eacute;.'
        GPO         = 'Directivas sin uso que complican la administraci&oacute;n y las auditor&iacute;as.'
        SYSVOL      = 'Contrase&ntilde;as expuestas en una carpeta que cualquier empleado del dominio puede leer.'
        DCs         = 'Son los servidores que controlan las identidades de toda la empresa: su compromiso es total.'
    }
    function Get-CatName($c) { if ($catName.ContainsKey($c)) { $catName[$c] } else { ConvertTo-HtmlText $c } }
    function Get-Pct($part, $total) { if ($total -le 0) { 100 } else { [int][math]::Round(100 * $part / $total) } }
    function Get-Pill($sev) { "<span class=`"pill $sev`" style=`"background:$($sevColor[$sev])`">$($sevLabel[$sev])</span>" }

    $sorted     = @($Findings | Sort-Object { $sevOrder[$_.Severidad] }, Categoria)
    $actionable = @($sorted | Where-Object { $_.Severidad -ne 'Info' })
    $count = @{}
    foreach ($s in $sevKeys) { $count[$s] = @($sorted | Where-Object { $_.Severidad -eq $s }).Count }

    # Puntaje heuristico 0-100: suma ponderada por severidad con saturacion exponencial
    $raw = 0
    foreach ($f in $sorted) { $raw += $sevWeight[$f.Severidad] }
    $score = [int][math]::Round(100 * (1 - [math]::Exp(-$raw / 60)))
    if ($score -ge 75) {
        $level = 'Cr&iacute;tico'; $levelColor = $sevColor.Critica
        $levelText = 'Un atacante que comprometa un solo equipo o la cuenta de un empleado tendr&iacute;a caminos directos para tomar el control total del dominio.'
    } elseif ($score -ge 50) {
        $level = 'Alto'; $levelColor = $sevColor.Alta
        $levelText = 'Existen debilidades explotables que facilitar&iacute;an a un atacante escalar hasta privilegios de administrador.'
    } elseif ($score -ge 25) {
        $level = 'Moderado'; $levelColor = $sevColor.Media
        $levelText = 'La base es razonable, pero hay brechas que conviene cerrar a corto plazo.'
    } else {
        $level = 'Bajo'; $levelColor = '#16a34a'
        $levelText = 'La configuraci&oacute;n sigue buenas pr&aacute;cticas; mantener la vigilancia y la mejora continua.'
    }

    # --- Tendencia: carga el historial de auditorias previas, agrega la actual y guarda
    $historial = @()
    if ($HistorialPath -and (Test-Path $HistorialPath)) {
        try { $historial = @(Get-Content $HistorialPath -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { $historial = @() }
    }
    $previous = $null
    if ($historial.Count -gt 0) { $previous = $historial[-1] }
    $current = [ordered]@{
        Fecha = $Stats.Fecha; Score = $score
        Critica = $count.Critica; Alta = $count.Alta; Media = $count.Media; Baja = $count.Baja; Total = $actionable.Count
    }
    if ($HistorialPath) {
        $historialGuardar = @($historial) + [pscustomobject]$current
        if ($historialGuardar.Count -gt 12) { $historialGuardar = $historialGuardar[-12..-1] }
        try {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $HistorialPath) -ErrorAction SilentlyContinue | Out-Null
            $historialGuardar | ConvertTo-Json -Depth 4 | Out-File -FilePath $HistorialPath -Encoding UTF8
        } catch { }
    }
    $puntos = @($historial) + [pscustomobject]$current
    function Get-Delta($nuevo, $viejo) {
        if ($null -eq $viejo) { return $null }
        $nuevo - $viejo
    }
    function Get-DeltaBadge($delta, $peorSiSube) {
        if ($null -eq $delta) { return '<span class="delta na">primera auditor&iacute;a</span>' }
        if ($delta -eq 0) { return '<span class="delta flat">&equiv; sin cambio</span>' }
        $sube = $delta -gt 0
        $peor = if ($peorSiSube) { $sube } else { -not $sube }
        $cls = if ($peor) { 'worse' } else { 'better' }
        $flecha = if ($sube) { '&uarr;' } else { '&darr;' }
        $num = [math]::Abs($delta)
        "<span class=`"delta $cls`">$flecha $num</span>"
    }
    $trendHtml = ''
    if ($puntos.Count -ge 2) {
        $w = 560; $h = 140; $padL = 28; $padR = 14; $padT = 16; $padB = 24
        $n = $puntos.Count
        $stepX = if ($n -gt 1) { ($w - $padL - $padR) / ($n - 1) } else { 0 }
        $coords = New-Object System.Collections.Generic.List[object]
        for ($i = 0; $i -lt $n; $i++) {
            $x = [math]::Round($padL + $i * $stepX, 1)
            $y = [math]::Round($padT + (($h - $padT - $padB) * (1 - ($puntos[$i].Score / 100.0))), 1)
            $coords.Add(@{ X = $x; Y = $y; P = $puntos[$i] })
        }
        $pathPts = ($coords | ForEach-Object { "$($_.X),$($_.Y)" }) -join ' '
        $areaPts = "$($padL),$($h - $padB) $pathPts $($coords[-1].X),$($h - $padB)"
        $dots = New-Object System.Text.StringBuilder
        for ($i = 0; $i -lt $coords.Count; $i++) {
            $c = $coords[$i]
            $isLast = $i -eq ($coords.Count - 1)
            $r = if ($isLast) { 4.5 } else { 3 }
            $fill = if ($isLast) { $levelColor } else { '#94a3b8' }
            [void]$dots.Append("<circle cx=`"$($c.X)`" cy=`"$($c.Y)`" r=`"$r`" fill=`"$fill`"><title>$(ConvertTo-HtmlText $c.P.Fecha): puntaje $($c.P.Score)</title></circle>")
        }
        $gridLines = ''
        foreach ($pct in 0, 25, 50, 75, 100) {
            $gy = [math]::Round($padT + (($h - $padT - $padB) * (1 - ($pct / 100.0))), 1)
            $gridLines += "<line x1=`"$padL`" y1=`"$gy`" x2=`"$($w - $padR)`" y2=`"$gy`" class=`"trend-grid`"/><text x=`"4`" y=`"$($gy + 3)`" class=`"trend-axis`">$pct</text>"
        }
        $trendSvg = @"
<svg viewBox="0 0 $w $h" class="trend-chart" role="img" aria-label="Evoluci&oacute;n del puntaje de riesgo a lo largo de $n auditor&iacute;as">
  $gridLines
  <polygon points="$areaPts" class="trend-area"/>
  <polyline points="$pathPts" class="trend-line"/>
  $($dots.ToString())
</svg>
"@
        $scoreDelta = Get-Delta $score ($(if ($previous) { $previous.Score } else { $null }))
        $critDelta  = Get-Delta $count.Critica ($(if ($previous) { $previous.Critica } else { $null }))
        $altaDelta  = Get-Delta $count.Alta ($(if ($previous) { $previous.Alta } else { $null }))

        # --- Barras comparativas: auditoria anterior vs actual, por severidad
        $cmpRows = New-Object System.Text.StringBuilder
        if ($previous) {
            $maxCmp = 1
            foreach ($s in 'Critica', 'Alta', 'Media', 'Baja') {
                $maxCmp = [math]::Max($maxCmp, [math]::Max([int]$previous.$s, [int]$count[$s]))
            }
            foreach ($s in 'Critica', 'Alta', 'Media', 'Baja') {
                $prevN = [int]$previous.$s; $curN = [int]$count[$s]
                $prevW = [math]::Round(100 * $prevN / $maxCmp, 2); $curW = [math]::Round(100 * $curN / $maxCmp, 2)
                [void]$cmpRows.Append(@"
<div class="cmp-row">
  <div class="bar-label">$($sevLabel[$s])</div>
  <div class="cmp-track">
    <div class="cmp-bar prev" style="width:$prevW%;background:$($sevColor[$s])" title="Anterior: $prevN"></div>
    <div class="cmp-bar cur" style="width:$curW%;background:$($sevColor[$s])" title="Actual: $curN"></div>
  </div>
  <div class="cmp-vals"><span class="muted">$prevN</span>&rarr;<b>$curN</b></div>
</div>
"@)
            }
        }

        $trendHtml = @"
<section class="card" id="tendencia">
  <h2>Tendencia</h2>
  <p class="lead">Evoluci&oacute;n del puntaje de riesgo entre auditor&iacute;as sucesivas registradas en este equipo.</p>
  <div class="trend-wrap">
    <div class="trend-chart-box">$trendSvg</div>
    <div class="trend-deltas">
      <div class="delta-item"><span>Puntaje de riesgo</span>$(Get-DeltaBadge $scoreDelta $true)</div>
      <div class="delta-item"><span>Hallazgos cr&iacute;ticos</span>$(Get-DeltaBadge $critDelta $true)</div>
      <div class="delta-item"><span>Hallazgos altos</span>$(Get-DeltaBadge $altaDelta $true)</div>
    </div>
  </div>
  $(if ($previous) { "<h3 class=`"cmp-title`">Comparaci&oacute;n por severidad</h3><div class=`"cmp-rows`">$($cmpRows.ToString())</div>" })
  <details class="methodology">
    <summary>&iquest;C&oacute;mo se calcula el puntaje?</summary>
    <p>Cada hallazgo suma puntos seg&uacute;n su severidad (Cr&iacute;tica 20, Alta 8, Media 3, Baja 1). La suma se transforma con saturaci&oacute;n exponencial para que el puntaje quede entre 0 y 100 y no crezca sin l&iacute;mite con dominios grandes. El historial se guarda en <code>$(ConvertTo-HtmlText (Split-Path -Leaf $HistorialPath))</code> junto a la carpeta de auditor&iacute;as; se conservan las &uacute;ltimas 12 corridas.</p>
  </details>
</section>
"@
    } elseif ($HistorialPath) {
        $trendHtml = @"
<section class="card" id="tendencia">
  <h2>Tendencia</h2>
  <p class="lead">Esta es la primera auditor&iacute;a registrada en este historial. A partir de la pr&oacute;xima corrida se mostrar&aacute; aqu&iacute; la evoluci&oacute;n del puntaje.</p>
</section>
"@
    }

    # --- Medidor de riesgo
    $gauge = @"
<svg viewBox="0 0 120 74" class="gauge" role="img" aria-label="Puntaje de riesgo $score de 100">
  <path d="M12 64 A48 48 0 0 1 108 64" pathLength="100" class="gauge-track"/>
  <path d="M12 64 A48 48 0 0 1 108 64" pathLength="100" class="gauge-value" style="stroke:$levelColor" stroke-dasharray="$score 100"/>
  <text x="60" y="58" class="gauge-num">$score</text>
  <text x="60" y="71" class="gauge-sub">de 100</text>
</svg>
"@

    # --- Dona por severidad
    $segs = New-Object System.Text.StringBuilder
    $legend = New-Object System.Text.StringBuilder
    $offset = 0.0
    foreach ($s in 'Critica', 'Alta', 'Media', 'Baja') {
        $n = $count[$s]
        if ($actionable.Count -gt 0 -and $n -gt 0) {
            $len = [math]::Round(100 * $n / $actionable.Count, 3)
            $gap = [math]::Round(100 - $len, 3)
            $off = [math]::Round(-$offset, 3)
            [void]$segs.Append("<circle cx=`"21`" cy=`"21`" r=`"15.9155`" fill=`"none`" stroke=`"$($sevColor[$s])`" stroke-width=`"6`" stroke-dasharray=`"$len $gap`" stroke-dashoffset=`"$off`"/>")
            $offset += $len
        }
        [void]$legend.Append("<li><span class=`"dot`" style=`"background:$($sevColor[$s])`"></span>$($sevLabel[$s])<b>$n</b></li>")
    }
    $donut = @"
<svg viewBox="0 0 42 42" class="donut" role="img" aria-label="$($actionable.Count) hallazgos por severidad">
  <circle cx="21" cy="21" r="15.9155" fill="none" stroke="#eef2f7" stroke-width="6"/>
  <g transform="rotate(-90 21 21)">$($segs.ToString())</g>
  <text x="21" y="22" class="donut-num">$($actionable.Count)</text>
  <text x="21" y="27" class="donut-sub">hallazgos</text>
</svg>
"@

    # --- Barras apiladas por categoria (ordenadas por riesgo ponderado)
    $cats = @($actionable | Group-Object Categoria | ForEach-Object {
        $w = 0; foreach ($f in $_.Group) { $w += $sevWeight[$f.Severidad] }
        [pscustomobject]@{ Name = $_.Name; Group = $_.Group; Total = $_.Count; Weight = $w }
    } | Sort-Object Weight -Descending)
    $maxCat = 1
    if ($cats.Count -gt 0) { $maxCat = ($cats | Measure-Object Total -Maximum).Maximum }
    $bars = New-Object System.Text.StringBuilder
    foreach ($c in $cats) {
        $parts = ''
        foreach ($s in 'Critica', 'Alta', 'Media', 'Baja') {
            $n = @($c.Group | Where-Object { $_.Severidad -eq $s }).Count
            if ($n -gt 0) {
                $w = [math]::Round(100 * $n / $maxCat, 2)
                $parts += "<span style=`"width:$w%;background:$($sevColor[$s])`" title=`"$n $($sevLabel[$s])`"></span>"
            }
        }
        [void]$bars.Append("<div class=`"bar-row`"><div class=`"bar-label`">$(Get-CatName $c.Name)</div><div class=`"bar-track`">$parts</div><div class=`"bar-val`">$($c.Total)</div></div>")
    }
    if ($cats.Count -eq 0) { [void]$bars.Append('<p class="lead">Sin hallazgos accionables.</p>') }

    # --- Indicadores de higiene
    $m = $Metrics
    $meterDefs = @(
        @{ Label = 'Usuarios habilitados con actividad reciente'; Value = (Get-Pct ($m.UsuariosHabilitados - $m.UsuariosInactivos) $m.UsuariosHabilitados)
           Detail = "$($m.UsuariosInactivos) de $($m.UsuariosHabilitados) cuentas sin uso en $($m.DiasInactividad) d&iacute;as" },
        @{ Label = 'Equipos con actividad reciente'; Value = (Get-Pct ($m.EquiposHabilitados - $m.EquiposInactivos) $m.EquiposHabilitados)
           Detail = "$($m.EquiposInactivos) de $($m.EquiposHabilitados) equipos sin contacto en $($m.DiasInactividad) d&iacute;as" },
        @{ Label = 'Equipos protegidos con LAPS'; Value = (Get-Pct $m.EquiposConLaps $m.EquiposNoDC)
           Detail = "$($m.EquiposConLaps) de $($m.EquiposNoDC) equipos con contrase&ntilde;a de administrador local &uacute;nica" },
        @{ Label = 'Equipos con sistema operativo soportado'; Value = (Get-Pct ($m.EquiposHabilitados - $m.EquiposSoSinSoporte) $m.EquiposHabilitados)
           Detail = "$($m.EquiposSoSinSoporte) equipos con sistema sin soporte del fabricante" }
    )
    $meters = New-Object System.Text.StringBuilder
    foreach ($d in $meterDefs) {
        $v = $d.Value
        $col = '#e11d48'; if ($v -ge 95) { $col = '#16a34a' } elseif ($v -ge 80) { $col = '#f59e0b' }
        [void]$meters.Append(@"
<div class="meter">
  <div class="meter-head"><span>$($d.Label)</span><b style="color:$col">$v%</b></div>
  <div class="meter-track"><div class="meter-fill" style="width:$v%;background:$col"></div><div class="meter-target" title="Objetivo: 95%"></div></div>
  <div class="meter-detail">$($d.Detail)</div>
</div>
"@)
    }

    # --- KPIs
    $critAlta = $count.Critica + $count.Alta
    $kpiDefs = @(
        @{ V = $Stats.UsuariosHabilitados; L = 'Usuarios habilitados'; S = "de $($Stats.Usuarios) cuentas en total"; Warn = $false },
        @{ V = $Stats.EquiposHabilitados; L = 'Equipos habilitados'; S = "$($Stats.DCs) controladores de dominio"; Warn = $false },
        @{ V = $Stats.CuentasPrivilegiadas; L = 'Cuentas privilegiadas'; S = "Domain Admins: $($m.DomainAdmins) (recomendado &le; 5)"; Warn = ($m.DomainAdmins -gt 5) },
        @{ V = $critAlta; L = 'Hallazgos cr&iacute;ticos y altos'; S = 'requieren acci&oacute;n en &le; 30 d&iacute;as'; Warn = ($critAlta -gt 0) },
        @{ V = $m.KrbtgtDias; L = 'D&iacute;as sin rotar krbtgt'; S = 'recomendado &le; 180 d&iacute;as'; Warn = ($m.KrbtgtDias -gt 180) }
    )
    $kpis = New-Object System.Text.StringBuilder
    foreach ($k in $kpiDefs) {
        $cls = 'card kpi'; if ($k.Warn) { $cls += ' warn' }
        [void]$kpis.Append("<div class=`"$cls`"><div class=`"v`">$($k.V)</div><div class=`"l`">$($k.L)</div><div class=`"s`">$($k.S)</div></div>")
    }

    # --- Resumen en lenguaje de negocio
    $domainTxt = ConvertTo-HtmlText $Stats.Dominio
    $summary = "Se analizaron <b>$($Stats.Usuarios)</b> cuentas de usuario y <b>$($Stats.Equipos)</b> equipos del dominio <b>$domainTxt</b>. " +
        "La auditor&iacute;a identific&oacute; <b>$($actionable.Count)</b> hallazgos de seguridad: <b>$($count.Critica)</b> cr&iacute;ticos, " +
        "<b>$($count.Alta)</b> altos, <b>$($count.Media)</b> medios y <b>$($count.Baja)</b> bajos."
    $critList = @($sorted | Where-Object { $_.Severidad -eq 'Critica' } | ForEach-Object { '<li>' + (ConvertTo-HtmlText $_.Hallazgo) + '</li>' })
    $critHtml = ''
    if ($critList.Count -gt 0) {
        $critHtml = "<div class=`"callout`" style=`"border-color:$($sevColor.Critica)`"><b>Requiere atenci&oacute;n inmediata:</b><ul>$($critList -join '')</ul></div>"
    }

    # --- Top 5 prioridades
    $prio = New-Object System.Text.StringBuilder
    $i = 0
    foreach ($f in ($actionable | Select-Object -First 5)) {
        $i++
        $impact = 'Revisar con el equipo t&eacute;cnico.'
        if ($catImpact.ContainsKey($f.Categoria)) { $impact = $catImpact[$f.Categoria] }
        $scope = ''
        $countBox = ''
        if ($f.Archivo) { $countBox = "<div class=`"prio-count`"><b>$($f.Cantidad)</b><span>objetos afectados</span></div>" }
        else { $scope = ' &middot; Configuraci&oacute;n del dominio' }
        $mitre = ''
        if ($f.MITRE) { $mitre = "<span class=`"tag`">MITRE ATT&amp;CK: $(ConvertTo-HtmlText $f.MITRE)</span>" }
        $fid = [array]::IndexOf($sorted, $f)
        [void]$prio.Append(@"
<div class="prio-item">
  <div class="prio-n">$i</div>
  <div>
    <div>$(Get-Pill $f.Severidad)<span class="tag">$(Get-CatName $f.Categoria)$scope</span>$mitre</div>
    <h3>$(ConvertTo-HtmlText $f.Hallazgo)</h3>
    <p class="why"><b>Por qu&eacute; importa:</b> $impact</p>
    <p class="fix"><b>Acci&oacute;n:</b> $(ConvertTo-HtmlText $f.Recomendacion)</p>
    <a class="link" href="#f-$fid">Ver detalle en el anexo &rarr;</a>
  </div>
  $countBox
</div>
"@)
    }

    # --- Hoja de ruta
    $phaseDefs = @(
        @{ Sev = 'Critica'; T = 'Inmediato';       W = '0 &ndash; 7 d&iacute;as' },
        @{ Sev = 'Alta';    T = 'Corto plazo';     W = 'hasta 30 d&iacute;as' },
        @{ Sev = 'Media';   T = 'Medio plazo';     W = 'hasta 90 d&iacute;as' },
        @{ Sev = 'Baja';    T = 'Mejora continua'; W = 'hasta 6 meses' }
    )
    $road = New-Object System.Text.StringBuilder
    foreach ($p in $phaseDefs) {
        $items = @($actionable | Where-Object { $_.Severidad -eq $p.Sev })
        $visible = @($items | Select-Object -First 3)
        $resto   = @($items | Select-Object -Skip 3)
        $li = ($visible | ForEach-Object { '<li>' + (ConvertTo-HtmlText $_.Hallazgo) + '</li>' }) -join ''
        if ($items.Count -eq 0) { $li = '<li class="more">Sin acciones en esta fase</li>' }
        $extra = ''
        if ($resto.Count -gt 0) {
            $restoLi = ($resto | ForEach-Object { '<li>' + (ConvertTo-HtmlText $_.Hallazgo) + '</li>' }) -join ''
            $extra = "<details class=`"phase-more`"><summary>Ver $($resto.Count) m&aacute;s</summary><ul>$restoLi</ul></details>"
        }
        [void]$road.Append("<div class=`"phase`" style=`"border-color:$($sevColor[$p.Sev])`"><h3>$($p.T)</h3><div class=`"when`">$($p.W)</div><div class=`"n`">$($items.Count)</div><ul>$li</ul>$extra</div>")
    }

    # --- Anexo tecnico: un desplegable por hallazgo con los objetos afectados (mismos datos que su CSV)
    $maxRows = 1000
    $colNames = @{
        SamAccountName = 'Cuenta'; Name = 'Nombre'; Enabled = 'Habilitado'; LastLogonDate = '&Uacute;ltimo inicio de sesi&oacute;n'
        PasswordLastSet = '&Uacute;ltimo cambio de contrase&ntilde;a'; PasswordNeverExpires = 'Contrase&ntilde;a nunca expira'
        WhenCreated = 'Creado'; Description = 'Descripci&oacute;n'; DistinguishedName = 'Ubicaci&oacute;n (DN)'
        OperatingSystem = 'Sistema operativo'; OperatingSystemVersion = 'Versi&oacute;n'; Path = 'Archivo'; LineNumber = 'L&iacute;nea'
        Department = 'Departamento'; Title = 'Cargo'; Habilitado = 'Habilitado'; UltimoLogon = '&Uacute;ltimo inicio de sesi&oacute;n'
        PwdNuncaExpira = 'Contrase&ntilde;a nunca expira'; TieneSPN = 'Tiene SPN'; EnProtectedUsers = 'En Protected Users'
        NoDelegable = 'No delegable'; DN = 'Ubicaci&oacute;n (DN)'; Miembro = 'Cuenta'; Grupo = 'Grupo'; Tipo = 'Tipo'
        SPN = 'SPN'; AdminCount = 'adminCount'; GroupScope = '&Aacute;mbito'; GroupCategory = 'Tipo de grupo'
        Nombre = 'Nombre'; Estado = 'Estado'; Creada = 'Creada'; Modificada = 'Modificada'; NumEnlaces = 'V&iacute;nculos'; Enlaces = 'Vinculada en'
    }
    function Format-Cell($v) {
        if ($null -eq $v) { return '' }
        if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd HH:mm') }
        if ($v -is [bool]) { if ($v) { return 'S&iacute;' } else { return 'No' } }
        if ($v -is [System.Collections.IEnumerable] -and $v -isnot [string]) { return [System.Net.WebUtility]::HtmlEncode((@($v) -join '; ')) }
        [System.Net.WebUtility]::HtmlEncode([string]$v)
    }
    $annex = New-Object System.Text.StringBuilder
    for ($idx = 0; $idx -lt $sorted.Count; $idx++) {
        $f = $sorted[$idx]
        $data = @($f.Datos | Where-Object { $_ -ne $null })
        $meta = "<div class=`"f-meta`"><div><span>Recomendaci&oacute;n</span>$(ConvertTo-HtmlText $f.Recomendacion)</div>"
        if ($f.MITRE)   { $meta += "<div><span>MITRE ATT&amp;CK</span>$(ConvertTo-HtmlText $f.MITRE)</div>" }
        if ($f.Archivo) { $meta += "<div><span>Evidencia</span><code>$(ConvertTo-HtmlText $f.Archivo)</code></div>" }
        $meta += '</div>'

        $countLbl = '<span></span>'   # mantiene la rejilla del encabezado alineada
        if ($data.Count -gt 0) {
            $cols =@($data[0].PSObject.Properties | ForEach-Object { $_.Name })
            $head = ($cols | ForEach-Object {
                if ($colNames.ContainsKey($_)) { "<th>$($colNames[$_])</th>" } else { "<th>$([System.Net.WebUtility]::HtmlEncode($_))</th>" }
            }) -join ''
            $body = New-Object System.Text.StringBuilder
            foreach ($row in ($data | Select-Object -First $maxRows)) {
                [void]$body.Append('<tr>')
                foreach ($c in $cols) { [void]$body.Append('<td>' + (Format-Cell $row.$c) + '</td>') }
                [void]$body.Append('</tr>')
            }
            $shown = [math]::Min($data.Count, $maxRows)
            $note = ''
            if ($data.Count -gt $maxRows) {
                $note = "<p class=`"f-note`">Se muestran los primeros $maxRows de $($data.Count) registros. La lista completa est&aacute; en <code>$($f.Archivo)</code>.</p>"
            }
            $detail = @"
<div class="f-tools"><input type="search" class="f-search" placeholder="Filtrar $shown registros&hellip;" aria-label="Filtrar los registros de este hallazgo"><span class="f-shown">$shown registros</span></div>
<div class="f-table"><table class="data"><thead><tr>$head</tr></thead><tbody>$($body.ToString())</tbody></table></div>
$note
"@
            $countLbl = "<span class=`"f-count`" title=`"Objetos afectados`">$($f.Cantidad)</span>"
        } else {
            $detail = '<p class="f-note">Hallazgo de configuraci&oacute;n general: no tiene una lista de objetos asociada.</p>'
        }
        $searchText = [System.Net.WebUtility]::HtmlEncode("$($f.Hallazgo) $($f.Categoria) $($f.MITRE)")
        [void]$annex.Append(@"
<details class="finding" id="f-$idx" data-sev="$($f.Severidad)" data-text="$searchText">
  <summary>$(Get-Pill $f.Severidad)<span class="f-area">$(Get-CatName $f.Categoria)</span><span class="f-title">$(ConvertTo-HtmlText $f.Hallazgo)</span>$countLbl<span class="chev" aria-hidden="true"></span></summary>
  <div class="f-body">$meta$detail</div>
</details>
"@)
    }
    $filterBtns = '<button class="active" data-sev="all">Todos (' + $sorted.Count + ')</button>'
    foreach ($s in $sevKeys) { if ($count[$s] -gt 0) { $filterBtns += "<button data-sev=`"$s`">$($sevLabel[$s]) ($($count[$s]))</button>" } }

    $css = @'
:root { --ink:#0f172a; --muted:#64748b; --line:#e2e8f0; --bg:#f1f5f9; --card:#ffffff; --brand:#1e3a8a; }
* { box-sizing:border-box; }
body { margin:0; font-family:"Segoe UI", system-ui, -apple-system, Roboto, Arial, sans-serif; color:var(--ink); background:var(--bg); line-height:1.5; }
.wrap { max-width:1180px; margin:0 auto; padding:0 24px; }
header.hero { background:linear-gradient(135deg,#0f172a 0%,#1e3a8a 60%,#2563eb 100%); color:#fff; padding:36px 0 92px; }
.hero .eyebrow { text-transform:uppercase; letter-spacing:.14em; font-size:12px; opacity:.75; }
.hero h1 { margin:6px 0 10px; font-size:32px; font-weight:650; line-height:1.2; }
.hero .meta { display:flex; flex-wrap:wrap; gap:6px 26px; font-size:14px; opacity:.92; }
.badge-conf { display:inline-block; border:1px solid rgba(255,255,255,.55); border-radius:999px; padding:1px 12px; font-size:12px; letter-spacing:.06em; text-transform:uppercase; }
main { margin-top:-64px; padding-bottom:48px; }
.card { background:var(--card); border-radius:16px; box-shadow:0 1px 2px rgba(15,23,42,.06), 0 6px 20px rgba(15,23,42,.06); padding:26px; }
section { margin-top:24px; }
h2 { font-size:20px; margin:0 0 4px; }
.lead { color:var(--muted); margin:0 0 20px; font-size:14px; }
.exec { display:grid; grid-template-columns:300px 1fr; gap:32px; align-items:center; }
.gauge { width:100%; max-width:270px; display:block; margin:0 auto; }
.gauge-track { fill:none; stroke:#e2e8f0; stroke-width:11; stroke-linecap:round; }
.gauge-value { fill:none; stroke-width:11; stroke-linecap:round; }
.gauge-num { font-size:26px; font-weight:700; text-anchor:middle; fill:var(--ink); }
.gauge-sub { font-size:7px; text-anchor:middle; fill:var(--muted); }
.level { text-align:center; margin-top:4px; }
.level span { display:inline-block; padding:4px 16px; border-radius:999px; color:#fff; font-size:14px; font-weight:600; }
.level small { display:block; color:var(--muted); font-size:12px; margin-top:6px; }
.summary p { margin:0 0 14px; font-size:15.5px; }
.callout { border-left:4px solid; background:#fff1f2; padding:12px 16px; border-radius:8px; font-size:14px; }
.callout ul { margin:6px 0 0; padding-left:20px; }
.kpis { display:grid; grid-template-columns:repeat(5,1fr); gap:16px; }
.kpi { padding:20px; }
.kpi .v { font-size:30px; font-weight:700; line-height:1.1; }
.kpi .l { font-size:13.5px; font-weight:600; margin-top:4px; }
.kpi .s { font-size:12px; color:var(--muted); margin-top:2px; }
.kpi.warn { border-top:4px solid #e11d48; }
.kpi.warn .v { color:#e11d48; }
.grid2 { display:grid; grid-template-columns:minmax(300px,380px) 1fr; gap:24px; }
.donut-wrap { display:flex; align-items:center; gap:24px; }
.donut { width:170px; height:170px; flex:none; }
.donut-num { font-size:9px; font-weight:700; text-anchor:middle; fill:var(--ink); }
.donut-sub { font-size:3.3px; text-anchor:middle; fill:var(--muted); }
.legend { list-style:none; margin:0; padding:0; font-size:14px; flex:1; }
.legend li { display:flex; align-items:center; gap:8px; padding:5px 0; border-bottom:1px dashed var(--line); }
.legend li:last-child { border-bottom:0; }
.legend b { margin-left:auto; }
.dot { width:11px; height:11px; border-radius:3px; display:inline-block; }
.bar-row { display:grid; grid-template-columns:180px 1fr 34px; align-items:center; gap:12px; padding:7px 0; font-size:14px; }
.bar-track { display:flex; height:16px; background:#f1f5f9; border-radius:999px; overflow:hidden; }
.bar-track span { display:block; height:100%; }
.bar-val { text-align:right; font-weight:600; }
.meters { display:grid; grid-template-columns:repeat(2,1fr); gap:22px 36px; }
.meter-head { display:flex; justify-content:space-between; align-items:baseline; gap:12px; font-size:14px; font-weight:600; }
.meter-head b { font-size:20px; }
.meter-track { position:relative; height:10px; background:#f1f5f9; border-radius:999px; margin:6px 0; }
.meter-fill { height:100%; border-radius:999px; min-width:4px; }
.meter-target { position:absolute; left:95%; top:-4px; width:2px; height:18px; background:var(--ink); opacity:.45; }
.meter-detail { font-size:12.5px; color:var(--muted); }
.prio { display:grid; gap:14px; }
.prio-item { display:grid; grid-template-columns:44px 1fr; gap:14px; border:1px solid var(--line); border-radius:12px; padding:16px 18px; }
.prio-n { width:38px; height:38px; border-radius:10px; background:#eef2ff; color:var(--brand); font-weight:700; font-size:17px; display:flex; align-items:center; justify-content:center; }
.prio-item h3 { margin:6px 0 6px; font-size:16.5px; }
.prio-item .why { margin:0 0 6px; font-size:14px; }
.prio-item .fix { margin:0; font-size:13.5px; color:#334155; }
.pill { display:inline-block; padding:1px 10px; border-radius:999px; font-size:12px; font-weight:600; color:#fff; white-space:nowrap; }
.pill.Media { color:#3b2a00; }
.tag { font-size:12px; color:var(--muted); margin-left:10px; }
.roadmap { display:grid; grid-template-columns:repeat(4,1fr); gap:16px; }
.phase { border-top:5px solid; border-radius:12px; background:#f8fafc; padding:16px; }
.phase h3 { margin:0; font-size:16px; }
.phase .when { font-size:12.5px; color:var(--muted); }
.phase .n { font-size:32px; font-weight:700; margin:4px 0 6px; }
.phase ul { margin:0; padding-left:18px; font-size:13px; }
.phase li { margin-bottom:5px; }
.phase li.more { list-style:none; margin-left:-18px; color:var(--muted); font-style:italic; }
.filters { display:flex; flex-wrap:wrap; gap:8px; margin-bottom:14px; }
.filters button { font:inherit; border:1px solid var(--line); background:#fff; border-radius:999px; padding:5px 14px; font-size:13px; cursor:pointer; }
.filters button.active { background:var(--ink); color:#fff; border-color:var(--ink); }
.table-scroll { overflow-x:auto; }
table { width:100%; border-collapse:collapse; font-size:13px; }
th { text-align:left; background:#f8fafc; color:#334155; font-weight:600; padding:10px; border-bottom:2px solid var(--line); white-space:nowrap; }
td { padding:10px; border-bottom:1px solid var(--line); vertical-align:top; }
td.num { text-align:right; font-variant-numeric:tabular-nums; }
td code { font-size:12px; background:#f1f5f9; padding:1px 6px; border-radius:4px; white-space:nowrap; }
footer { margin-top:28px; font-size:12.5px; color:var(--muted); }
/* Navegacion fija */
.topnav { position:sticky; top:0; z-index:20; background:rgba(255,255,255,.9); backdrop-filter:saturate(1.4) blur(10px); -webkit-backdrop-filter:saturate(1.4) blur(10px); border-bottom:1px solid var(--line); }
.topnav .wrap { display:flex; align-items:center; gap:2px; height:54px; overflow-x:auto; }
.topnav .brand { font-weight:700; font-size:14px; margin-right:14px; white-space:nowrap; display:flex; align-items:center; gap:8px; }
.topnav .brand i { width:10px; height:10px; border-radius:50%; display:inline-block; box-shadow:0 0 0 3px rgba(0,0,0,.06); }
.topnav a { color:#334155; text-decoration:none; font-size:13.5px; padding:6px 10px; border-radius:8px; white-space:nowrap; transition:background .15s, color .15s; }
.topnav a:hover, .topnav a.active { background:#eef2ff; color:var(--brand); }
.topnav .spacer { flex:1; }
.btn { font:inherit; font-size:13px; font-weight:600; border:1px solid transparent; border-radius:9px; padding:7px 14px; background:var(--brand); color:#fff; cursor:pointer; white-space:nowrap; transition:filter .15s; }
.btn:hover { filter:brightness(1.12); }
.btn.ghost { background:#fff; color:var(--ink); border-color:var(--line); }
.btn.ghost:hover { background:#f8fafc; filter:none; }
:focus-visible { outline:2px solid #2563eb; outline-offset:2px; }
section[id] { scroll-margin-top:72px; }
header.hero { position:relative; overflow:hidden; }
header.hero::after { content:""; position:absolute; right:-140px; top:-160px; width:480px; height:480px; border-radius:50%; background:radial-gradient(circle, rgba(255,255,255,.16), rgba(255,255,255,0) 70%); pointer-events:none; }
.hero .sub { margin:0 0 14px; font-size:15px; opacity:.85; max-width:720px; }
/* Escala de severidad */
.sev-scale { margin-top:18px; padding-top:14px; border-top:1px solid var(--line); display:grid; gap:7px; font-size:12.5px; color:#334155; }
.sev-scale div { display:grid; grid-template-columns:84px 1fr; gap:8px; align-items:start; }
.sev-scale .pill { justify-self:start; }
/* Prioridades */
.prio-item { grid-template-columns:44px 1fr auto; transition:border-color .15s, box-shadow .15s; }
.prio-item:hover { border-color:#cbd5e1; box-shadow:0 4px 16px rgba(15,23,42,.06); }
.prio-count { text-align:center; min-width:96px; align-self:center; background:#f8fafc; border-radius:12px; padding:12px 10px; }
.prio-count b { display:block; font-size:26px; line-height:1.1; }
.prio-count span { font-size:11.5px; color:var(--muted); }
.link { display:inline-block; margin-top:8px; font-size:13px; font-weight:600; color:var(--brand); text-decoration:none; }
.link:hover { text-decoration:underline; }
/* Anexo en acordeon */
.annex-tools { display:flex; flex-wrap:wrap; gap:10px; align-items:center; margin-bottom:12px; }
.annex-tools .filters { margin:0; flex:1; }
.annex-sub { display:flex; flex-wrap:wrap; gap:10px; align-items:center; justify-content:space-between; margin-bottom:14px; font-size:13px; color:var(--muted); }
.annex-sub .actions { display:flex; gap:8px; }
.search { font:inherit; font-size:13.5px; border:1px solid var(--line); border-radius:10px; padding:8px 12px 8px 34px; min-width:300px; background:#fff url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='16' height='16' fill='none' stroke='%2364748b' stroke-width='2' viewBox='0 0 24 24'%3E%3Ccircle cx='11' cy='11' r='7'/%3E%3Cpath d='m20 20-3.5-3.5'/%3E%3C/svg%3E") no-repeat 11px center; }
.finding { border:1px solid var(--line); border-radius:12px; margin-bottom:10px; background:#fff; overflow:hidden; transition:box-shadow .15s, border-color .15s; }
.finding[open] { box-shadow:0 6px 22px rgba(15,23,42,.08); border-color:#cbd5e1; }
.finding summary { list-style:none; cursor:pointer; display:grid; grid-template-columns:96px 170px 1fr auto 18px; gap:12px; align-items:center; padding:13px 16px; }
.finding summary::-webkit-details-marker { display:none; }
.finding summary:hover { background:#f8fafc; }
.finding summary .pill { justify-self:start; }
.f-area { font-size:13px; color:var(--muted); }
.f-title { font-weight:600; font-size:14.5px; }
.f-count { font-size:12.5px; font-weight:700; background:#f1f5f9; border-radius:999px; padding:2px 10px; font-variant-numeric:tabular-nums; }
.chev { width:8px; height:8px; border-right:2px solid #64748b; border-bottom:2px solid #64748b; transform:rotate(45deg); transition:transform .2s; justify-self:center; margin-top:-4px; }
.finding[open] .chev { transform:rotate(-135deg); margin-top:4px; }
.f-body { padding:2px 16px 18px; border-top:1px solid var(--line); background:linear-gradient(#fbfcfe, #fff 60px); }
.f-meta { display:grid; grid-template-columns:2fr 1fr 1fr; gap:18px; padding:14px 0; font-size:13.5px; }
.f-meta span { display:block; font-size:11px; font-weight:600; text-transform:uppercase; letter-spacing:.07em; color:var(--muted); margin-bottom:2px; }
.f-tools { display:flex; flex-wrap:wrap; gap:12px; align-items:center; margin-bottom:8px; }
.f-search { font:inherit; font-size:13px; border:1px solid var(--line); border-radius:8px; padding:6px 10px; min-width:260px; background:#fff; }
.f-shown { font-size:12.5px; color:var(--muted); }
.f-table { max-height:420px; overflow:auto; border:1px solid var(--line); border-radius:10px; background:#fff; }
table.data { font-size:12.5px; }
table.data th { position:sticky; top:0; z-index:1; }
table.data td { white-space:nowrap; padding:7px 10px; }
table.data tbody tr:nth-child(even) { background:#fafbfc; }
table.data tbody tr:hover { background:#eef2ff; }
.f-note { font-size:12.5px; color:var(--muted); margin:10px 0 0; }
.empty { text-align:center; color:var(--muted); padding:28px; border:1px dashed var(--line); border-radius:12px; }
.to-top { position:fixed; right:22px; bottom:22px; width:44px; height:44px; border-radius:50%; background:var(--ink); color:#fff; display:flex; align-items:center; justify-content:center; text-decoration:none; font-size:18px; box-shadow:0 8px 20px rgba(15,23,42,.25); opacity:.88; transition:opacity .15s, transform .15s; }
.to-top:hover { opacity:1; transform:translateY(-2px); }
/* Animaciones sutiles al cargar */
@keyframes gaugeIn { from { stroke-dasharray:0 100; } }
@keyframes reveal { from { clip-path:inset(0 100% 0 0); } to { clip-path:inset(0 0 0 0); } }
@keyframes fadeUp { from { opacity:0; transform:translateY(10px); } }
@keyframes fadeIn { from { opacity:0; } }
.gauge-value { animation:gaugeIn 1.3s cubic-bezier(.2,.8,.2,1) both; }
.bar-track span, .meter-fill { animation:reveal 1.1s cubic-bezier(.2,.8,.2,1) both; }
.donut g { animation:fadeIn 1s ease-out both; }
main > section { animation:fadeUp .55s ease-out both; }
@media (prefers-reduced-motion: reduce) { *, *::before, *::after { animation:none !important; transition:none !important; scroll-behavior:auto !important; } }
@media (max-width:960px) {
  .exec, .grid2 { grid-template-columns:1fr; } .kpis { grid-template-columns:repeat(2,1fr); }
  .roadmap, .meters { grid-template-columns:1fr; } .bar-row { grid-template-columns:120px 1fr 30px; }
  .finding summary { grid-template-columns:auto 1fr auto 16px; } .f-area { display:none; }
  .f-meta { grid-template-columns:1fr; } .search, .f-search { min-width:0; width:100%; }
  .prio-item { grid-template-columns:40px 1fr; } .prio-count { grid-column:2; justify-self:start; }
  .topnav a { display:none; }
}
/* Tendencia */
.trend-wrap { display:grid; grid-template-columns:1fr 220px; gap:24px; align-items:center; }
.trend-chart-box { background:#f8fafc; border-radius:12px; padding:12px; }
.trend-chart { width:100%; height:auto; display:block; }
.trend-grid { stroke:#e2e8f0; stroke-width:1; }
.trend-axis { font-size:7px; fill:var(--muted); }
.trend-area { fill:rgba(37,99,235,.08); stroke:none; }
.trend-line { fill:none; stroke:var(--brand); stroke-width:2.4; stroke-linejoin:round; stroke-linecap:round; }
.trend-deltas { display:grid; gap:10px; }
.delta-item { display:flex; justify-content:space-between; align-items:center; gap:10px; font-size:13.5px; background:#f8fafc; border-radius:10px; padding:10px 14px; }
.delta { font-weight:700; font-size:13.5px; white-space:nowrap; }
.delta.worse { color:#e11d48; }
.delta.better { color:#16a34a; }
.delta.flat { color:var(--muted); font-weight:600; }
.delta.na { color:var(--muted); font-weight:500; font-size:12px; font-style:italic; }
.cmp-title { font-size:15px; margin:22px 0 10px; }
.cmp-rows { display:grid; gap:10px; }
.cmp-row { display:grid; grid-template-columns:130px 1fr 92px; align-items:center; gap:12px; font-size:13.5px; }
.cmp-track { position:relative; height:20px; background:#f1f5f9; border-radius:999px; overflow:hidden; }
.cmp-bar { position:absolute; left:0; top:0; height:100%; border-radius:999px; }
.cmp-bar.prev { opacity:.32; height:8px; top:6px; }
.cmp-bar.cur { height:20px; opacity:.95; }
.cmp-vals { text-align:right; font-variant-numeric:tabular-nums; }
.cmp-vals .muted { color:var(--muted); margin-right:4px; }
details.methodology { margin-top:18px; border-top:1px solid var(--line); padding-top:12px; }
details.methodology summary { cursor:pointer; font-weight:600; font-size:13.5px; color:var(--brand); list-style:none; }
details.methodology summary::-webkit-details-marker { display:none; }
details.methodology summary::before { content:"\25B8"; display:inline-block; margin-right:6px; transition:transform .15s; }
details.methodology[open] summary::before { transform:rotate(90deg); }
details.methodology p { font-size:13px; color:#334155; margin:8px 0 0; }
/* Fases de la hoja de ruta: acordeon para el resto de los hallazgos */
details.phase-more { margin-top:6px; }
details.phase-more summary { cursor:pointer; font-size:12.5px; font-weight:600; color:var(--brand); list-style:none; }
details.phase-more summary::-webkit-details-marker { display:none; }
details.phase-more summary::before { content:"\25B8"; display:inline-block; margin-right:4px; transition:transform .15s; }
details.phase-more[open] summary::before { transform:rotate(90deg); }
details.phase-more ul { margin:6px 0 0; padding-left:18px; font-size:13px; }
details.phase-more li { margin-bottom:5px; }
@media (max-width:960px) { .trend-wrap { grid-template-columns:1fr; } .cmp-row { grid-template-columns:100px 1fr 70px; } }
@media print {
  * { -webkit-print-color-adjust:exact; print-color-adjust:exact; animation:none !important; }
  body { background:#fff; }
  .topnav, .to-top, .annex-tools, .annex-sub .actions, .f-tools, .link { display:none !important; }
  .card { box-shadow:none; border:1px solid var(--line); break-inside:avoid; }
  #anexo.card { break-inside:auto; }
  .finding { break-inside:avoid; }
  .f-table { max-height:none; overflow:visible; }
  table.data td { white-space:normal; }
  .kpis { grid-template-columns:repeat(5,1fr); }
  /* Forzar visible el contenido de los acordeones de metodologia/hoja de ruta aunque no esten abiertos */
  details.methodology > *:not(summary), details.phase-more > *:not(summary) { display:block !important; }
  details.methodology summary::before, details.phase-more summary::before { display:none; }
}
'@
    $js = @'
(function () {
  // Busqueda sin distinguir mayusculas ni tildes
  function norm(s) { return (s || '').toLowerCase().normalize('NFD').replace(/\p{Diacritic}/gu, ''); }
  var findings = Array.prototype.slice.call(document.querySelectorAll('.finding'));
  findings.forEach(function (d) { d._t = norm(d.getAttribute('data-text') + ' ' + d.textContent); });
  var state = { sev: 'all', q: '' };
  var buttons = document.querySelectorAll('.filters button');
  var search = document.getElementById('annex-search');
  var counter = document.getElementById('annex-count');
  var empty = document.getElementById('annex-empty');

  function apply() {
    var shown = 0;
    findings.forEach(function (d) {
      var ok = (state.sev === 'all' || d.getAttribute('data-sev') === state.sev) && (!state.q || d._t.indexOf(state.q) !== -1);
      d.hidden = !ok;
      if (ok) { shown++; }
    });
    counter.textContent = 'Mostrando ' + shown + ' de ' + findings.length + ' hallazgos';
    empty.hidden = shown > 0;
  }
  function setSev(sev) {
    state.sev = sev;
    buttons.forEach(function (x) {
      var on = x.getAttribute('data-sev') === sev;
      x.classList.toggle('active', on);
      x.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
    apply();
  }
  buttons.forEach(function (b) { b.addEventListener('click', function () { setSev(b.getAttribute('data-sev')); }); });
  search.addEventListener('input', function () { state.q = norm(search.value.trim()); apply(); });
  document.getElementById('expand-all').addEventListener('click', function () {
    findings.forEach(function (d) { if (!d.hidden) { d.open = true; } });
  });
  document.getElementById('collapse-all').addEventListener('click', function () {
    findings.forEach(function (d) { d.open = false; });
  });

  // Filtro dentro de la tabla de cada hallazgo
  document.querySelectorAll('.f-search').forEach(function (inp) {
    var box = inp.closest('.finding');
    var rows = Array.prototype.slice.call(box.querySelectorAll('tbody tr'));
    rows.forEach(function (r) { r._t = norm(r.textContent); });
    var label = box.querySelector('.f-shown');
    inp.addEventListener('input', function () {
      var q = norm(inp.value.trim()), n = 0;
      rows.forEach(function (r) { var ok = !q || r._t.indexOf(q) !== -1; r.hidden = !ok; if (ok) { n++; } });
      label.textContent = q ? (n + ' de ' + rows.length + ' registros') : (rows.length + ' registros');
    });
  });

  // Enlaces "Ver detalle": limpian filtros, abren el hallazgo y lo muestran
  document.querySelectorAll('a[href^="#f-"]').forEach(function (a) {
    a.addEventListener('click', function (e) {
      var t = document.getElementById(a.getAttribute('href').slice(1));
      if (!t) { return; }
      e.preventDefault();
      search.value = ''; state.q = '';
      setSev('all');
      t.open = true;
      t.scrollIntoView({ behavior: 'smooth', block: 'start' });
    });
  });

  // Resaltar la seccion visible en la navegacion
  var links = document.querySelectorAll('.topnav a[href^="#"]');
  if ('IntersectionObserver' in window) {
    var obs = new IntersectionObserver(function (entries) {
      entries.forEach(function (en) {
        if (en.isIntersecting) {
          links.forEach(function (l) { l.classList.toggle('active', l.getAttribute('href') === '#' + en.target.id); });
        }
      });
    }, { rootMargin: '-35% 0px -60% 0px' });
    document.querySelectorAll('main section[id]').forEach(function (s) { obs.observe(s); });
  }

  document.getElementById('btn-print').addEventListener('click', function () { window.print(); });
  apply();

  // Enlace directo a un hallazgo (Resumen.html#f-3): se abre al cargar
  if (location.hash.indexOf('#f-') === 0) {
    var target = document.getElementById(location.hash.slice(1));
    if (target) { target.open = true; target.scrollIntoView(); }
  }
})();
'@

    $html = @"
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Informe de seguridad de Active Directory</title>
<style>$css</style>
</head>
<body>
<nav class="topnav" aria-label="Secciones del informe">
  <div class="wrap">
    <span class="brand"><i style="background:$levelColor" title="Riesgo $level"></i>Informe AD &middot; $domainTxt</span>
    <a href="#resumen">Resumen</a><a href="#riesgo">Riesgo</a>$(if ($trendHtml) { '<a href="#tendencia">Tendencia</a>' })<a href="#higiene">Higiene</a><a href="#prioridades">Prioridades</a><a href="#ruta">Hoja de ruta</a><a href="#anexo">Anexo t&eacute;cnico</a>
    <span class="spacer"></span>
    <button class="btn" id="btn-print" type="button">Exportar PDF</button>
  </div>
</nav>
<header class="hero">
  <div class="wrap">
    <div class="eyebrow">Informe ejecutivo de seguridad</div>
    <h1>Estado de seguridad de Active Directory</h1>
    <p class="sub">Evaluaci&oacute;n de identidades, privilegios, pol&iacute;ticas y controladores de dominio, con un plan de remediaci&oacute;n priorizado.</p>
    <div class="meta">
      <span>Dominio: <b>$domainTxt</b></span>
      <span>Fecha: <b>$($Stats.Fecha)</b></span>
      <span>Nivel funcional: <b>$(ConvertTo-HtmlText $Stats.NivelDominio)</b></span>
      <span class="badge-conf">Confidencial</span>
    </div>
  </div>
</header>
<main class="wrap">

  <section class="card" id="resumen">
    <div class="exec">
      <div>
        $gauge
        <div class="level"><span style="background:$levelColor">Riesgo $level</span><small>Puntaje de riesgo (0 = m&iacute;nimo, 100 = m&aacute;ximo)</small></div>
      </div>
      <div class="summary">
        <h2>Resumen ejecutivo</h2>
        <p>$summary</p>
        <p><b>&iquest;Qu&eacute; significa?</b> $levelText</p>
        $critHtml
      </div>
    </div>
  </section>

  <section class="kpis">$($kpis.ToString())</section>

  <section class="grid2" id="riesgo">
    <div class="card">
      <h2>Hallazgos por severidad</h2>
      <p class="lead">Distribuci&oacute;n de los problemas detectados seg&uacute;n su gravedad.</p>
      <div class="donut-wrap">$donut<ul class="legend">$($legend.ToString())</ul></div>
      <div class="sev-scale">
        <div>$(Get-Pill 'Critica')<span>Explotable hoy, con impacto sobre todo el dominio.</span></div>
        <div>$(Get-Pill 'Alta')<span>Camino probable hacia privilegios de administrador.</span></div>
        <div>$(Get-Pill 'Media')<span>Debilita las defensas o facilita el movimiento del atacante.</span></div>
        <div>$(Get-Pill 'Baja')<span>Orden e higiene administrativa.</span></div>
      </div>
    </div>
    <div class="card">
      <h2>&Aacute;reas con m&aacute;s riesgo</h2>
      <p class="lead">N&uacute;mero de hallazgos por &aacute;rea, ordenadas por riesgo ponderado.</p>
      $($bars.ToString())
    </div>
  </section>

  $trendHtml

  <section class="card" id="higiene">
    <h2>Higiene de identidades y equipos</h2>
    <p class="lead">Porcentaje de cumplimiento frente al objetivo recomendado (l&iacute;nea vertical: 95%).</p>
    <div class="meters">$($meters.ToString())</div>
  </section>

  <section class="card" id="prioridades">
    <h2>Prioridades principales</h2>
    <p class="lead">Las cinco acciones con mayor reducci&oacute;n de riesgo, explicadas en t&eacute;rminos de negocio.</p>
    <div class="prio">$($prio.ToString())</div>
  </section>

  <section class="card" id="ruta">
    <h2>Hoja de ruta de remediaci&oacute;n</h2>
    <p class="lead">Plan escalonado seg&uacute;n la severidad. Cada cambio se prueba en laboratorio y se aplica en ventana de mantenimiento.</p>
    <div class="roadmap">$($road.ToString())</div>
  </section>

  <section class="card" id="anexo">
    <h2>Anexo t&eacute;cnico: detalle de hallazgos</h2>
    <p class="lead">Para el equipo de TI. Despliegue cada hallazgo para ver la recomendaci&oacute;n y la lista de objetos afectados (los mismos datos de su CSV).</p>
    <div class="annex-tools">
      <div class="filters" role="group" aria-label="Filtrar por severidad">$filterBtns</div>
      <input type="search" id="annex-search" class="search" placeholder="Buscar hallazgo, cuenta o equipo&hellip;" aria-label="Buscar en los hallazgos y sus objetos">
    </div>
    <div class="annex-sub">
      <span id="annex-count"></span>
      <span class="actions"><button class="btn ghost" id="expand-all" type="button">Expandir todo</button><button class="btn ghost" id="collapse-all" type="button">Contraer todo</button></span>
    </div>
    $($annex.ToString())
    <p class="empty" id="annex-empty" hidden>Ning&uacute;n hallazgo coincide con la b&uacute;squeda.</p>
  </section>

  <footer>
    <p><b>Metodolog&iacute;a:</b> auditor&iacute;a de solo lectura del directorio (cuentas, grupos privilegiados, pol&iacute;ticas, delegaciones, GPO, SYSVOL y configuraci&oacute;n de los controladores de dominio), alineada con buenas pr&aacute;cticas de Microsoft, CIS y MITRE ATT&amp;CK.
    El puntaje es un indicador interno ponderado por severidad (Cr&iacute;tica 20, Alta 8, Media 3, Baja 1) y sirve para medir la evoluci&oacute;n entre auditor&iacute;as; se recomienda contrastarlo con PingCastle o Purple Knight.</p>
    <p>Documento confidencial. Contiene informaci&oacute;n sensible sobre la seguridad de la organizaci&oacute;n: distribuir solo a personal autorizado.</p>
  </footer>
</main>
<a href="#" class="to-top" aria-label="Volver arriba" title="Volver arriba">&uarr;</a>
<script>$js</script>
</body>
</html>
"@
    $html | Out-File -FilePath $Path -Encoding UTF8
}

if ($Demo) {
    # Registros ficticios con la misma forma que los CSV reales, para ver los desplegables del anexo
    $rnd   = New-Object System.Random 42
    $first = 'Ana', 'Carlos', 'Diana', 'Eduardo', 'Fernanda', 'Gabriel', 'Helena', 'Ivan', 'Julia', 'Luis', 'Marta', 'Nicolas', 'Olga', 'Pablo', 'Rosa', 'Sergio'
    $last  = 'Gomez', 'Rodriguez', 'Martinez', 'Lopez', 'Garcia', 'Perez', 'Sanchez', 'Ramirez', 'Torres', 'Flores', 'Rivera', 'Castro'
    $depts = 'Finanzas', 'Ventas', 'RRHH', 'Operaciones', 'TI', 'Logistica'
    function Get-DemoRows($File, $N) {
        $now = Get-Date
        $rows = for ($i = 1; $i -le [math]::Min($N, 150); $i++) {
            $fn = $first[$rnd.Next($first.Count)]; $ln = $last[$rnd.Next($last.Count)]; $dep = $depts[$rnd.Next($depts.Count)]
            switch -Wildcard ($File) {
                'SYSVOL-*' {
                    [pscustomobject]@{ Path = "\\empresa.local\SYSVOL\empresa.local\Policies\{$([guid]::NewGuid().ToString().ToUpper())}\Machine\Preferences\Groups\Groups.xml"; LineNumber = 3 }
                }
                'DCs-*' {
                    [pscustomobject]@{ DC = ('DC0' + $i); SO = 'Windows Server 2016 Standard'; UltimoParche = $now.AddDays(-$rnd.Next(20, 120)); SMB1 = $false
                        SMBFirmaObligatoria = $true; LDAPServerIntegrity = 1; RunAsPPL = $null; SpoolerEstado = 'Running' }
                }
                'Equipos-*' {
                    $os = 'Windows 11 Pro'
                    if ($File -like '*Windows10*') { $os = 'Windows 10 Pro' }
                    if ($File -like '*SinSoporte*') { $os = ('Windows 7 Professional', 'Windows Server 2012 R2 Standard', 'Windows Server 2008 R2 Standard')[$rnd.Next(3)] }
                    $name = 'PC-' + ($dep + 'XX').Substring(0, 3).ToUpper() + '-' + $rnd.Next(100, 999)
                    [pscustomobject]@{ Name = $name; Enabled = $true; OperatingSystem = $os; LastLogonDate = $now.AddDays(-$rnd.Next(5, 400))
                        PasswordLastSet = $now.AddDays(-$rnd.Next(30, 500)); WhenCreated = $now.AddDays(-$rnd.Next(500, 3000))
                        DistinguishedName = "CN=$name,OU=$dep,OU=Equipos,DC=empresa,DC=local" }
                }
                'GPO-*' {
                    [pscustomobject]@{ Nombre = "GPO-Prueba-$i"; Estado = 'AllSettingsEnabled'; Creada = $now.AddDays(-$rnd.Next(400, 3000))
                        Modificada = $now.AddDays(-$rnd.Next(100, 400)); NumEnlaces = 0; Enlaces = '' }
                }
                'Grupos-*' {
                    [pscustomobject]@{ Name = "GG_Proyecto_$dep$i"; GroupScope = 'Global'; GroupCategory = 'Security'
                        WhenCreated = $now.AddDays(-$rnd.Next(300, 3000)); DistinguishedName = "CN=GG_Proyecto_$dep$i,OU=Grupos,DC=empresa,DC=local" }
                }
                'Confianzas*' {
                    [pscustomobject]@{ Name = 'filial.local'; Direction = 'BiDirectional'; TrustType = 'Uplevel'; SIDFilteringQuarantined = $false; SelectiveAuthentication = $false }
                }
                'Privilegiados-*' {
                    $sam = ('adm.' + $fn.Substring(0, 1) + $ln).ToLower()
                    [pscustomobject]@{ Grupo = 'Domain Admins'; Miembro = $sam; Tipo = 'user'; Habilitado = $true; UltimoLogon = $now.AddDays(-$rnd.Next(1, 200))
                        PwdNuncaExpira = ($rnd.Next(2) -eq 0); TieneSPN = ($File -like '*SPN*'); EnProtectedUsers = $false; NoDelegable = $false
                        DN = "CN=$fn $ln (admin),OU=Admins,DC=empresa,DC=local" }
                }
                default {
                    $sam = ($fn.Substring(0, 1) + $ln).ToLower() + $rnd.Next(1, 99)
                    if ($File -like '*Kerberoast*') { $sam = 'svc_' + ('sql', 'backup', 'web', 'erp', 'sharepoint')[$rnd.Next(5)] + $i }
                    [pscustomobject]@{ SamAccountName = $sam; Name = "$fn $ln"; Enabled = $true; LastLogonDate = $now.AddDays(-$rnd.Next(91, 900))
                        PasswordLastSet = $now.AddDays(-$rnd.Next(100, 2000)); PasswordNeverExpires = ($rnd.Next(3) -eq 0)
                        WhenCreated = $now.AddDays(-$rnd.Next(900, 4000)); Department = $dep
                        DistinguishedName = "CN=$fn $ln,OU=$dep,OU=Usuarios,DC=empresa,DC=local" }
                }
            }
        }
        @($rows)
    }
    function New-DemoFinding($Sev, $Cat, $Title, $N, $Mitre, $Fix, $File) {
        $rows = @()
        if ($File) { $rows = Get-DemoRows $File $N }
        [pscustomobject]@{ Severidad = $Sev; Categoria = $Cat; Hallazgo = $Title; Cantidad = $N; MITRE = $Mitre; Recomendacion = $Fix; Archivo = $File; Datos = $rows }
    }
    $demoFindings = @(
        New-DemoFinding 'Critica' 'SYSVOL' 'Contrasenas GPP (cpassword) en SYSVOL: descifrables por cualquier usuario' 2 'T1552.006' 'Eliminar esas preferencias de GPO y cambiar INMEDIATAMENTE las contrasenas de las cuentas afectadas (MS14-025).' 'SYSVOL-cpassword.csv'
        New-DemoFinding 'Critica' 'Privilegios' 'Cuentas privilegiadas con SPN (Kerberoasting directo a admin)' 2 'T1558.003' 'Quitar privilegios a cuentas de servicio o eliminar el SPN; migrar a gMSA.' 'Privilegiados-ConSPN.csv'
        New-DemoFinding 'Alta' 'Privilegios' 'Domain Admins tiene 14 usuarios (recomendado: 2-5)' 14 'T1078.002' 'Reducir al minimo; delegar tareas concretas con permisos granulares sobre OUs.' 'Privilegiados-DomainAdmins.csv'
        New-DemoFinding 'Alta' 'LAPS' 'LAPS no desplegado (esquema sin atributos de LAPS)' 1 'T1078.003, T1550.002 (Pass-the-Hash)' 'Desplegar Windows LAPS: Update-LapsADSchema, permisos sobre las OUs y GPO de Windows LAPS.' ''
        New-DemoFinding 'Alta' 'Dominio' 'Contrasena de krbtgt sin cambiar hace 1460 dias' 1 'T1558.001 (Golden Ticket)' 'Rotar krbtgt dos veces, esperando la replicacion entre ambas. Repetir cada 180 dias.' ''
        New-DemoFinding 'Alta' 'Kerberos' 'Cuentas de usuario con SPN (Kerberoasting)' 11 'T1558.003' 'Migrar a gMSA; si no es posible, contrasenas de 25+ caracteres, solo AES y sin privilegios administrativos.' 'Usuarios-Kerberoastable.csv'
        New-DemoFinding 'Alta' 'Kerberos' 'Usuarios sin preautenticacion Kerberos (AS-REP Roasting)' 3 'T1558.004' 'Set-ADAccountControl <usuario> -DoesNotRequirePreAuth $false' 'Usuarios-ASREPRoastable.csv'
        New-DemoFinding 'Alta' 'Privilegios' 'Grupos Operators (Account/Server/Print/Backup) con miembros' 6 'T1078.002, T1003.003' 'Vaciar estos grupos heredados; usar delegacion granular.' 'Privilegiados-Operators.csv'
        New-DemoFinding 'Alta' 'Equipos' 'Equipos con sistema operativo sin soporte' 37 'T1190, T1210' 'Actualizar o aislar en un segmento de red restringido hasta su retiro.' 'Equipos-SO-SinSoporte.csv'
        New-DemoFinding 'Alta' 'DCs' 'Servicio Print Spooler en ejecucion en DCs' 2 'T1187 (coercion), CVE-2021-34527' 'Detener y deshabilitar Spooler en todos los DCs por GPO.' 'DCs-Spooler.csv'
        New-DemoFinding 'Alta' 'Usuarios' 'Descripcion con posibles contrasenas (revisar en AD; el CSV no incluye el texto)' 4 'T1552' 'Borrar la contrasena de la descripcion y cambiar la contrasena de la cuenta.' 'Usuarios-DescripcionSospechosa.csv'
        New-DemoFinding 'Media' 'Usuarios' 'Usuarios habilitados sin inicio de sesion en 90 dias' 142 'T1078.002' 'Confirmar con RRHH/responsables, deshabilitar y mover a una OU de bajas.' 'Usuarios-Inactivos.csv'
        New-DemoFinding 'Media' 'Usuarios' 'Usuarios con contrasena que nunca expira' 88 'T1078' 'Quitar la marca en usuarios normales; las cuentas de servicio deben migrar a gMSA.' 'Usuarios-PasswordNeverExpires.csv'
        New-DemoFinding 'Media' 'Equipos' 'Equipos con Windows 10 (fin de soporte 14/10/2025, salvo ESU)' 120 '' 'Migrar a Windows 11 o confirmar que estan cubiertos por ESU.' 'Equipos-Windows10.csv'
        New-DemoFinding 'Media' 'Equipos' 'Equipos habilitados sin contacto con el dominio en 90 dias' 61 '' 'Verificar, deshabilitar y mover a una OU de bajas.' 'Equipos-Inactivos.csv'
        New-DemoFinding 'Media' 'Dominio' 'MachineAccountQuota = 10 (cualquier usuario puede unir equipos al dominio)' 1 'T1136.002, abuso de RBCD' 'Poner ms-DS-MachineAccountQuota a 0 y delegar la union de equipos a un grupo especifico.' ''
        New-DemoFinding 'Media' 'Privilegios' "Cuentas privilegiadas fuera de Protected Users y sin 'cuenta confidencial, no delegable'" 14 'T1550, T1558' 'Agregar a Protected Users (probar antes) y marcar la cuenta como no delegable.' 'Privilegiados-SinProteccion.csv'
        New-DemoFinding 'Media' 'DCs' 'Firma LDAP no obligatoria (LDAPServerIntegrity distinto de 2)' 2 'T1557' 'Exigir firma LDAP por GPO tras auditar los eventos 2889.' 'DCs-SinFirmaLDAP.csv'
        New-DemoFinding 'Media' 'DCs' 'LSA Protection (RunAsPPL) no habilitada' 2 'T1003.001' 'RunAsPPL = 1 (probar compatibilidad de drivers y agentes).' 'DCs-SinRunAsPPL.csv'
        New-DemoFinding 'Media' 'Dominio' 'Papelera de reciclaje de AD deshabilitada' 1 '' 'Habilitar la caracteristica Recycle Bin del bosque.' ''
        New-DemoFinding 'Baja' 'GPO' 'GPOs sin vincular' 23 '' 'Hacer copia (Backup-GPO) y eliminar las que no se usen.' 'GPO-SinVincular.csv'
        New-DemoFinding 'Baja' 'Grupos' 'Grupos vacios (posibles restos)' 45 '' 'Revisar y eliminar los que no tengan uso.' 'Grupos-Vacios.csv'
        New-DemoFinding 'Baja' 'Privilegios' 'Usuarios con adminCount=1 que ya no son privilegiados (ACL heredada bloqueada)' 9 '' 'Poner adminCount a 0 y reactivar la herencia de permisos.' 'Usuarios-AdminCountHuerfano.csv'
        New-DemoFinding 'Info' 'Dominio' 'Relaciones de confianza existentes (revisar si siguen siendo necesarias)' 1 '' 'Eliminar confianzas obsoletas; activar SID filtering donde aplique.' 'Confianzas.csv'
    )
    $demoStats = [pscustomobject]@{
        Dominio = 'empresa.local (DEMO)'; NivelDominio = 'Windows2012R2Domain'; NivelBosque = 'Windows2012R2Forest'; DCs = 2
        Usuarios = 812; UsuariosHabilitados = 704; Equipos = 655; EquiposHabilitados = 598; CuentasPrivilegiadas = 23
        Fecha = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    }
    $demoMetrics = [pscustomobject]@{
        UsuariosHabilitados = 704; UsuariosInactivos = 142; EquiposHabilitados = 598; EquiposInactivos = 61
        EquiposNoDC = 596; EquiposConLaps = 0; EquiposSoSinSoporte = 157; DomainAdmins = 14; KrbtgtDias = 1460; DiasInactividad = 90
    }
    $demoPath = Join-Path $OutputPath 'Resumen.html'
    # Historial sintetico (4 auditorias previas) para mostrar la seccion de tendencia en la demo
    $demoHistorialPath = Join-Path $OutputPath 'Historial-Demo.json'
    $demoHoy = Get-Date
    $demoHistorial = @(
        [pscustomobject]@{ Fecha = $demoHoy.AddMonths(-9).ToString('yyyy-MM-dd HH:mm'); Score = 81; Critica = 5; Alta = 11; Media = 9; Baja = 6; Total = 31 }
        [pscustomobject]@{ Fecha = $demoHoy.AddMonths(-6).ToString('yyyy-MM-dd HH:mm'); Score = 74; Critica = 4; Alta = 10; Media = 8; Baja = 7; Total = 29 }
        [pscustomobject]@{ Fecha = $demoHoy.AddMonths(-3).ToString('yyyy-MM-dd HH:mm'); Score = 66; Critica = 3; Alta = 10; Media = 7; Baja = 6; Total = 26 }
        [pscustomobject]@{ Fecha = $demoHoy.AddDays(-30).ToString('yyyy-MM-dd HH:mm'); Score = 58; Critica = 3; Alta = 9; Media = 6; Baja = 5; Total = 23 }
    )
    $demoHistorial | ConvertTo-Json -Depth 4 | Out-File -FilePath $demoHistorialPath -Encoding UTF8
    New-ADExecutiveReport -Findings $demoFindings -Stats $demoStats -Metrics $demoMetrics -Path $demoPath -HistorialPath $demoHistorialPath
    Write-Host "Informe de demostracion generado: $demoPath" -ForegroundColor Green
    return
}

Import-Module ActiveDirectory
$gpAvailable = $true
try { Import-Module GroupPolicy } catch { $gpAvailable = $false; Write-Warning 'Modulo GroupPolicy no disponible: se omite el analisis de GPOs.' }

function Add-Finding {
    param(
        [string]$Severity, [string]$Category, [string]$Title, $Data, [string]$Name,
        [string]$Mitre = '', [string]$Fix = '', [int]$Count = -1
    )
    $items = @($Data | Where-Object { $_ -ne $null })
    if ($Count -lt 0) { $Count = $items.Count }
    if ($Count -eq 0) { return }
    $file = ''
    if ($items.Count -gt 0 -and $Name) {
        $file = "$Name.csv"
        $items | Export-Csv -Path (Join-Path $OutputPath $file) -NoTypeInformation -Encoding UTF8
    }
    # Datos: objetos afectados, para el detalle desplegable del informe (no se exporta a Hallazgos.csv)
    $script:findings.Add([pscustomobject]@{
        Severidad = $Severity; Categoria = $Category; Hallazgo = $Title; Cantidad = $Count
        MITRE = $Mitre; Recomendacion = $Fix; Archivo = $file; Datos = $items
    })
}

function Test-SchemaAttr([string]$LdapName) {
    [bool](Get-ADObject -SearchBase $schemaNC -LDAPFilter "(lDAPDisplayName=$LdapName)" -ErrorAction SilentlyContinue)
}

$now    = Get-Date
$cutoff = $now.AddDays(-$InactiveDays)

# ---------------------------------------------------------------- Dominio y bosque
Write-Host '[1/8] Dominio y bosque...' -ForegroundColor Cyan
$domain     = Get-ADDomain
$forest     = Get-ADForest
$rootDSE    = Get-ADRootDSE
$schemaNC   = $rootDSE.schemaNamingContext
$configNC   = $rootDSE.configurationNamingContext
$domainSid  = $domain.DomainSID.Value
$rootDomain = Get-ADDomain -Identity $forest.RootDomain
$rootSid    = $rootDomain.DomainSID.Value

$dcs = @(Get-ADDomainController -Filter *)
$dcs | Select-Object Name, HostName, IPv4Address, Site, OperatingSystem, IsGlobalCatalog, IsReadOnly,
    @{ n = 'FSMO'; e = { $_.OperationMasterRoles -join ', ' } } |
    Export-Csv (Join-Path $OutputPath 'Inventario-DCs.csv') -NoTypeInformation -Encoding UTF8
$dcDns = @($dcs | ForEach-Object { $_.ComputerObjectDN })

if ($domain.DomainMode -match '2000|2003|2008') {
    Add-Finding 'Media' 'Dominio' "Nivel funcional del dominio antiguo ($($domain.DomainMode))" -Count 1 `
        -Fix 'Retirar DCs antiguos y elevar el nivel funcional a 2016 para habilitar protecciones modernas (Protected Users completo, AES, etc.).'
}
if ($forest.ForestMode -match '2000|2003|2008') {
    Add-Finding 'Media' 'Dominio' "Nivel funcional del bosque antiguo ($($forest.ForestMode))" -Count 1 `
        -Fix 'Elevar el nivel funcional del bosque tras elevar todos los dominios.'
}
$oldDCs = $dcs | Where-Object { $_.OperatingSystem -match '2003|2008|2012' } | Select-Object Name, OperatingSystem
Add-Finding 'Alta' 'Dominio' 'Controladores de dominio con sistema operativo sin soporte' $oldDCs 'DCs-SO-Obsoleto' `
    -Fix 'Migrar los DCs a Windows Server 2022/2025 y despromover los antiguos.'

$recycle = Get-ADOptionalFeature -Filter "Name -eq 'Recycle Bin Feature'"
if (-not $recycle.EnabledScopes -or $recycle.EnabledScopes.Count -eq 0) {
    Add-Finding 'Media' 'Dominio' 'Papelera de reciclaje de AD deshabilitada' -Count 1 `
        -Fix "Enable-ADOptionalFeature 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target $($forest.Name)"
}

$krbtgt = Get-ADUser krbtgt -Properties PasswordLastSet
$krbAge = [int]($now - $krbtgt.PasswordLastSet).TotalDays
if ($krbAge -gt 180) {
    Add-Finding 'Alta' 'Dominio' "Contrasena de krbtgt sin cambiar hace $krbAge dias" -Count 1 -Mitre 'T1558.001 (Golden Ticket)' `
        -Fix 'Rotar krbtgt dos veces, esperando la replicacion entre ambas (script New-KrbtgtKeys de Microsoft). Repetir cada 180 dias.'
}

$maq = (Get-ADObject $domain.DistinguishedName -Properties 'ms-DS-MachineAccountQuota').'ms-DS-MachineAccountQuota'
if ($maq -gt 0) {
    Add-Finding 'Media' 'Dominio' "MachineAccountQuota = $maq (cualquier usuario puede unir equipos al dominio)" -Count 1 `
        -Mitre 'T1136.002, abuso de RBCD' -Fix 'Poner ms-DS-MachineAccountQuota a 0 y delegar la union de equipos a un grupo especifico sobre una OU.'
}

$dsService = Get-ADObject "CN=Directory Service,CN=Windows NT,CN=Services,$configNC" -Properties dSHeuristics
if ($dsService.dSHeuristics -and $dsService.dSHeuristics.Length -ge 7 -and $dsService.dSHeuristics[6] -eq '2') {
    Add-Finding 'Alta' 'Dominio' 'dSHeuristics permite operaciones LDAP anonimas' -Count 1 -Mitre 'T1087.002' `
        -Fix 'Restablecer el septimo caracter de dSHeuristics a 0.'
}

$preWin2k = Get-ADGroup -Identity 'S-1-5-32-554' -Properties Member
$anonMembers = $preWin2k.Member | Where-Object { $_ -match 'CN=S-1-1-0,|CN=S-1-5-7,' }
Add-Finding 'Media' 'Dominio' "'Pre-Windows 2000 Compatible Access' contiene Everyone o Anonymous" $anonMembers 'PreWin2000-Anonimo' `
    -Mitre 'T1087.002' -Fix 'Quitar Everyone/Anonymous Logon del grupo; dejar solo Authenticated Users si se necesita.'

$trusts = @(Get-ADTrust -Filter * -ErrorAction SilentlyContinue | Select-Object Name, Direction, TrustType, ForestTransitive,
    SIDFilteringQuarantined, SIDFilteringForestAware, SelectiveAuthentication, WhenCreated)
Add-Finding 'Info' 'Dominio' 'Relaciones de confianza existentes (revisar si siguen siendo necesarias)' $trusts 'Confianzas' `
    -Fix 'Eliminar confianzas obsoletas; activar SID filtering y autenticacion selectiva donde aplique.'

# ---------------------------------------------------------------- Politicas de contrasena
Write-Host '[2/8] Politicas de contrasena...' -ForegroundColor Cyan
$pp = Get-ADDefaultDomainPasswordPolicy
$pp | Select-Object MinPasswordLength, ComplexityEnabled, MaxPasswordAge, MinPasswordAge, PasswordHistoryCount,
    LockoutThreshold, LockoutDuration, LockoutObservationWindow, ReversibleEncryptionEnabled |
    Export-Csv (Join-Path $OutputPath 'Politica-Contrasenas.csv') -NoTypeInformation -Encoding UTF8
if ($pp.MinPasswordLength -lt 12) {
    $sev = 'Media'; if ($pp.MinPasswordLength -lt 8) { $sev = 'Alta' }
    Add-Finding $sev 'Contrasenas' "Longitud minima de contrasena = $($pp.MinPasswordLength)" -Count 1 -Mitre 'T1110' `
        -Fix 'Minimo 12-14 caracteres para usuarios (frases de paso) y 15+ para cuentas privilegiadas via FGPP.'
}
if (-not $pp.ComplexityEnabled) {
    Add-Finding 'Alta' 'Contrasenas' 'Complejidad de contrasena deshabilitada' -Count 1 -Mitre 'T1110' -Fix 'Habilitar complejidad o usar longitud >= 14 con lista de contrasenas prohibidas.'
}
if ($pp.LockoutThreshold -eq 0) {
    Add-Finding 'Media' 'Contrasenas' 'Sin bloqueo de cuenta por intentos fallidos' -Count 1 -Mitre 'T1110.003 (Password spraying)' `
        -Fix 'Umbral de bloqueo 5-10 intentos con ventana y duracion de 15 minutos.'
}
if ($pp.ReversibleEncryptionEnabled) {
    Add-Finding 'Alta' 'Contrasenas' 'Cifrado reversible habilitado en la politica por defecto' -Count 1 -Mitre 'T1003' -Fix 'Deshabilitar el cifrado reversible.'
}
$fgpp = @(Get-ADFineGrainedPasswordPolicy -Filter * -ErrorAction SilentlyContinue |
    Select-Object Name, Precedence, MinPasswordLength, ComplexityEnabled, LockoutThreshold, MaxPasswordAge,
        @{ n = 'AppliesTo'; e = { $_.AppliesTo -join '; ' } })
if ($fgpp.Count -gt 0) { $fgpp | Export-Csv (Join-Path $OutputPath 'Politicas-FGPP.csv') -NoTypeInformation -Encoding UTF8 }
else {
    Add-Finding 'Baja' 'Contrasenas' 'No hay politicas de contrasena especificas (FGPP) para cuentas privilegiadas o de servicio' -Count 1 `
        -Fix 'Crear FGPP con 15+ caracteres para administradores y 25+ para cuentas de servicio.'
}

# ---------------------------------------------------------------- Usuarios
Write-Host '[3/8] Usuarios...' -ForegroundColor Cyan
$userProps = 'Enabled', 'LastLogonDate', 'PasswordLastSet', 'PasswordNeverExpires', 'PasswordNotRequired',
    'DoesNotRequirePreAuth', 'AllowReversiblePasswordEncryption', 'UseDESKeyOnly', 'TrustedForDelegation',
    'TrustedToAuthForDelegation', 'msDS-AllowedToDelegateTo', 'ServicePrincipalName', 'AdminCount',
    'SIDHistory', 'Description', 'WhenCreated', 'AccountNotDelegated', 'Title', 'Department'
$users = @(Get-ADUser -Filter * -Properties $userProps)
$userByDn = @{}
foreach ($u in $users) { $userByDn[$u.DistinguishedName] = $u }
$enabledUsers = @($users | Where-Object Enabled)

# La descripcion se enmascara si parece contener una contrasena, para no propagarla a los CSV ni al informe
$userCols = 'SamAccountName', 'Name', 'Enabled', 'LastLogonDate', 'PasswordLastSet', 'PasswordNeverExpires',
    'WhenCreated',
    @{ n = 'Description'; e = { if ($_.Description -match 'pass|pwd|contrase|clave') { '[oculta: posible contrasena]' } else { $_.Description } } },
    'DistinguishedName'
$users | Select-Object ($userCols + 'Department', 'Title') |
    Export-Csv (Join-Path $OutputPath 'Inventario-Usuarios.csv') -NoTypeInformation -Encoding UTF8

$inactiveUsers = $enabledUsers | Where-Object {
    ($_.LastLogonDate -and $_.LastLogonDate -lt $cutoff) -or (-not $_.LastLogonDate -and $_.WhenCreated -lt $cutoff)
} | Select-Object $userCols
Add-Finding 'Media' 'Usuarios' "Usuarios habilitados sin inicio de sesion en $InactiveDays dias" $inactiveUsers 'Usuarios-Inactivos' `
    -Mitre 'T1078.002' -Fix 'Confirmar con RRHH/responsables, deshabilitar y mover a una OU de bajas; eliminar tras un periodo de retencion.'

$pne = $enabledUsers | Where-Object PasswordNeverExpires | Select-Object $userCols
Add-Finding 'Media' 'Usuarios' 'Usuarios con contrasena que nunca expira' $pne 'Usuarios-PasswordNeverExpires' `
    -Mitre 'T1078' -Fix 'Quitar la marca en usuarios normales; las cuentas de servicio deben migrar a gMSA.'

$pnr = $enabledUsers | Where-Object PasswordNotRequired | Select-Object $userCols
Add-Finding 'Alta' 'Usuarios' 'Usuarios con PASSWD_NOTREQD (pueden tener contrasena vacia)' $pnr 'Usuarios-PasswordNotRequired' `
    -Mitre 'T1078' -Fix 'Set-ADUser <usuario> -PasswordNotRequired $false y forzar el cambio de contrasena.'

$asrep = $enabledUsers | Where-Object DoesNotRequirePreAuth | Select-Object $userCols
Add-Finding 'Alta' 'Kerberos' 'Usuarios sin preautenticacion Kerberos (AS-REP Roasting)' $asrep 'Usuarios-ASREPRoastable' `
    -Mitre 'T1558.004' -Fix 'Set-ADAccountControl <usuario> -DoesNotRequirePreAuth $false'

$reversible = $enabledUsers | Where-Object AllowReversiblePasswordEncryption | Select-Object $userCols
Add-Finding 'Alta' 'Usuarios' 'Usuarios con cifrado reversible de contrasena' $reversible 'Usuarios-CifradoReversible' `
    -Mitre 'T1003.006' -Fix 'Deshabilitar la opcion y forzar cambio de contrasena.'

$des = $enabledUsers | Where-Object UseDESKeyOnly | Select-Object $userCols
Add-Finding 'Media' 'Kerberos' 'Usuarios con cifrado DES unicamente' $des 'Usuarios-DES' -Fix 'Quitar USE_DES_KEY_ONLY; usar AES.'

$kerberoast = $enabledUsers | Where-Object { $_.ServicePrincipalName -and $_.SamAccountName -ne 'krbtgt' } |
    Select-Object SamAccountName, Name, PasswordLastSet, PasswordNeverExpires, LastLogonDate, AdminCount,
        @{ n = 'SPN'; e = { $_.ServicePrincipalName -join '; ' } }, DistinguishedName
Add-Finding 'Alta' 'Kerberos' 'Cuentas de usuario con SPN (Kerberoasting)' $kerberoast 'Usuarios-Kerberoastable' `
    -Mitre 'T1558.003' -Fix 'Migrar a gMSA; si no es posible, contrasenas de 25+ caracteres, solo AES y sin privilegios administrativos.'

$uncUsers = $enabledUsers | Where-Object TrustedForDelegation | Select-Object $userCols
Add-Finding 'Alta' 'Delegacion' 'Usuarios con delegacion sin restricciones' $uncUsers 'Usuarios-DelegacionSinRestriccion' `
    -Mitre 'T1558' -Fix 'Quitar la delegacion sin restricciones; usar delegacion restringida (o RBCD) solo hacia los servicios necesarios.'

$protoTrans = $users | Where-Object TrustedToAuthForDelegation |
    Select-Object SamAccountName, Enabled, @{ n = 'DelegaA'; e = { $_.'msDS-AllowedToDelegateTo' -join '; ' } }, DistinguishedName
Add-Finding 'Media' 'Delegacion' 'Usuarios con delegacion restringida con transicion de protocolo' $protoTrans 'Usuarios-DelegacionTransicionProtocolo' `
    -Mitre 'T1558' -Fix 'Revisar si es necesaria; limitar los SPN destino.'

$sidHist = $users | Where-Object { $_.SIDHistory.Count -gt 0 } |
    Select-Object SamAccountName, Enabled, @{ n = 'SIDHistory'; e = { $_.SIDHistory -join '; ' } }, DistinguishedName
Add-Finding 'Media' 'Usuarios' 'Usuarios con SIDHistory (restos de migraciones)' $sidHist 'Usuarios-SIDHistory' `
    -Mitre 'T1134.005' -Fix 'Limpiar SIDHistory una vez completada la migracion.'

$descPwd = $users | Where-Object { $_.Description -match 'pass|pwd|contrase|clave' } | Select-Object SamAccountName, Enabled, DistinguishedName
Add-Finding 'Alta' 'Usuarios' "Descripcion con posibles contrasenas (revisar en AD; el CSV no incluye el texto)" $descPwd 'Usuarios-DescripcionSospechosa' `
    -Mitre 'T1552' -Fix 'Borrar la contrasena de la descripcion y cambiar la contrasena de la cuenta.'

$guest = $users | Where-Object { $_.SID.Value -eq "$domainSid-501" -and $_.Enabled } | Select-Object $userCols
Add-Finding 'Alta' 'Usuarios' 'Cuenta Guest (Invitado) habilitada' $guest 'Usuario-Guest' -Mitre 'T1078.001' -Fix 'Deshabilitar la cuenta Guest.'

$builtinAdmin = $users | Where-Object { $_.SID.Value -eq "$domainSid-500" }
if ($builtinAdmin -and $builtinAdmin.PasswordLastSet -lt $now.AddDays(-365)) {
    Add-Finding 'Media' 'Privilegios' "Contrasena del Administrator integrado sin cambiar hace $([int]($now - $builtinAdmin.PasswordLastSet).TotalDays) dias" -Count 1 `
        -Mitre 'T1078.002' -Fix 'Cambiar la contrasena, guardarla en caja fuerte y usar el Administrator solo como cuenta de emergencia.'
}

# ---------------------------------------------------------------- Grupos privilegiados
Write-Host '[4/8] Grupos privilegiados...' -ForegroundColor Cyan
$privGroups = @(
    @{ Sid = "$domainSid-512"; Server = $domain.DNSRoot },        # Domain Admins
    @{ Sid = "$rootSid-519";   Server = $forest.RootDomain },     # Enterprise Admins
    @{ Sid = "$rootSid-518";   Server = $forest.RootDomain },     # Schema Admins
    @{ Sid = 'S-1-5-32-544';   Server = $domain.DNSRoot },        # Administrators
    @{ Sid = 'S-1-5-32-548';   Server = $domain.DNSRoot },        # Account Operators
    @{ Sid = 'S-1-5-32-549';   Server = $domain.DNSRoot },        # Server Operators
    @{ Sid = 'S-1-5-32-550';   Server = $domain.DNSRoot },        # Print Operators
    @{ Sid = 'S-1-5-32-551';   Server = $domain.DNSRoot },        # Backup Operators
    @{ Sid = "$domainSid-520"; Server = $domain.DNSRoot },        # Group Policy Creator Owners
    @{ Sid = "$domainSid-526"; Server = $domain.DNSRoot },        # Key Admins
    @{ Sid = "$rootSid-527";   Server = $forest.RootDomain }      # Enterprise Key Admins
)
$dnsAdmins = Get-ADGroup -Filter "Name -eq 'DnsAdmins'" -ErrorAction SilentlyContinue
if ($dnsAdmins) { $privGroups += @{ Sid = $dnsAdmins.SID.Value; Server = $domain.DNSRoot } }

$protectedUsers = @()
try { $protectedUsers = @(Get-ADGroupMember -Identity "$domainSid-525" -Recursive | ForEach-Object { $_.distinguishedName }) } catch { }

$privRows = foreach ($pg in $privGroups) {
    try {
        $g = Get-ADGroup -Identity $pg.Sid -Server $pg.Server
        foreach ($m in @(Get-ADGroupMember -Identity $g -Server $pg.Server -Recursive)) {
            $u = $userByDn[$m.distinguishedName]
            [pscustomobject]@{
                Grupo              = $g.Name
                GrupoSID           = $pg.Sid
                Miembro            = $m.SamAccountName
                Tipo               = $m.objectClass
                Habilitado         = if ($u) { $u.Enabled } else { '' }
                UltimoLogon        = if ($u) { $u.LastLogonDate } else { '' }
                PasswordLastSet    = if ($u) { $u.PasswordLastSet } else { '' }
                PwdNuncaExpira     = if ($u) { $u.PasswordNeverExpires } else { '' }
                TieneSPN           = if ($u) { [bool]$u.ServicePrincipalName } else { '' }
                EnProtectedUsers   = $protectedUsers -contains $m.distinguishedName
                NoDelegable        = if ($u) { $u.AccountNotDelegated } else { '' }
                DN                 = $m.distinguishedName
            }
        }
    } catch { Write-Warning "No se pudo leer el grupo $($pg.Sid): $($_.Exception.Message)" }
}
$privRows = @($privRows)
$privRows | Export-Csv (Join-Path $OutputPath 'Privilegiados-Miembros.csv') -NoTypeInformation -Encoding UTF8

$daUsers = @($privRows | Where-Object { $_.GrupoSID -eq "$domainSid-512" -and $_.Tipo -eq 'user' })
if ($daUsers.Count -gt 5) {
    Add-Finding 'Alta' 'Privilegios' "Domain Admins tiene $($daUsers.Count) usuarios (recomendado: 2-5)" $daUsers 'Privilegiados-DomainAdmins' `
        -Mitre 'T1078.002' -Fix 'Reducir al minimo; delegar tareas concretas con permisos granulares sobre OUs.'
}
$ea = $privRows | Where-Object { $_.GrupoSID -in @("$rootSid-519", "$rootSid-518") }
Add-Finding 'Media' 'Privilegios' 'Enterprise Admins / Schema Admins con miembros permanentes' $ea 'Privilegiados-EA-SA' `
    -Fix 'Deben estar vacios salvo durante cambios planificados.'
$operators = $privRows | Where-Object { $_.GrupoSID -in @('S-1-5-32-548', 'S-1-5-32-549', 'S-1-5-32-550', 'S-1-5-32-551') }
Add-Finding 'Alta' 'Privilegios' 'Grupos Operators (Account/Server/Print/Backup) con miembros' $operators 'Privilegiados-Operators' `
    -Mitre 'T1078.002, T1003.003' -Fix 'Vaciar estos grupos heredados; usar delegacion granular.'
if ($dnsAdmins) {
    $dnsM = $privRows | Where-Object { $_.GrupoSID -eq $dnsAdmins.SID.Value }
    Add-Finding 'Media' 'Privilegios' 'DnsAdmins con miembros (puede escalar a SYSTEM en DCs)' $dnsM 'Privilegiados-DnsAdmins' -Fix 'Vaciar o limitar al minimo.'
}

$privUsers = @($privRows | Where-Object Tipo -eq 'user' | Sort-Object DN -Unique)
$privSpn = $privUsers | Where-Object TieneSPN
Add-Finding 'Critica' 'Privilegios' 'Cuentas privilegiadas con SPN (Kerberoasting directo a admin)' $privSpn 'Privilegiados-ConSPN' `
    -Mitre 'T1558.003' -Fix 'Quitar privilegios a cuentas de servicio o eliminar el SPN; migrar a gMSA.'
$privPne = $privUsers | Where-Object { $_.PwdNuncaExpira -eq $true }
Add-Finding 'Alta' 'Privilegios' 'Cuentas privilegiadas con contrasena que nunca expira' $privPne 'Privilegiados-PwdNuncaExpira' -Fix 'Quitar la marca y aplicar FGPP de administradores.'
$privInactive = $privUsers | Where-Object { $_.Habilitado -eq $true -and $_.UltimoLogon -and $_.UltimoLogon -lt $cutoff }
Add-Finding 'Alta' 'Privilegios' "Cuentas privilegiadas habilitadas sin uso en $InactiveDays dias" $privInactive 'Privilegiados-Inactivos' `
    -Mitre 'T1078.002' -Fix 'Deshabilitar y retirar de los grupos privilegiados.'
$privUnprotected = $privUsers | Where-Object { $_.Habilitado -eq $true -and -not $_.EnProtectedUsers -and $_.NoDelegable -ne $true }
Add-Finding 'Media' 'Privilegios' "Cuentas privilegiadas fuera de Protected Users y sin 'cuenta confidencial, no delegable'" $privUnprotected 'Privilegiados-SinProteccion' `
    -Mitre 'T1550, T1558' -Fix "Agregar a Protected Users (probar antes) y marcar 'Account is sensitive and cannot be delegated'."

$privDnSet = @{}
foreach ($p in $privUsers) { $privDnSet[$p.DN] = $true }
$orphanAdminCount = $users | Where-Object { $_.AdminCount -eq 1 -and -not $privDnSet.ContainsKey($_.DistinguishedName) -and $_.SamAccountName -ne 'krbtgt' } |
    Select-Object SamAccountName, Enabled, DistinguishedName
Add-Finding 'Baja' 'Privilegios' 'Usuarios con adminCount=1 que ya no son privilegiados (ACL heredada bloqueada)' $orphanAdminCount 'Usuarios-AdminCountHuerfano' `
    -Fix 'Poner adminCount a 0 y reactivar la herencia de permisos.'

# ---------------------------------------------------------------- Equipos
Write-Host '[5/8] Equipos...' -ForegroundColor Cyan
$compProps = @('Enabled', 'LastLogonDate', 'OperatingSystem', 'OperatingSystemVersion', 'TrustedForDelegation',
    'TrustedToAuthForDelegation', 'msDS-AllowedToDelegateTo', 'PasswordLastSet', 'WhenCreated', 'IPv4Address')
$hasLegacyLaps = Test-SchemaAttr 'ms-Mcs-AdmPwdExpirationTime'
$hasWinLaps    = Test-SchemaAttr 'msLAPS-PasswordExpirationTime'
$hasRbcd       = Test-SchemaAttr 'msDS-AllowedToActOnBehalfOfOtherIdentity'
if ($hasLegacyLaps) { $compProps += 'ms-Mcs-AdmPwdExpirationTime' }
if ($hasWinLaps)    { $compProps += 'msLAPS-PasswordExpirationTime' }
if ($hasRbcd)       { $compProps += 'msDS-AllowedToActOnBehalfOfOtherIdentity' }

$computers = @(Get-ADComputer -Filter * -Properties $compProps)
$enabledComputers = @($computers | Where-Object Enabled)
$compCols = 'Name', 'Enabled', 'OperatingSystem', 'OperatingSystemVersion', 'LastLogonDate', 'PasswordLastSet', 'WhenCreated', 'DistinguishedName'
$computers | Select-Object $compCols | Export-Csv (Join-Path $OutputPath 'Inventario-Equipos.csv') -NoTypeInformation -Encoding UTF8

$inactiveComp = $enabledComputers | Where-Object {
    ($_.LastLogonDate -and $_.LastLogonDate -lt $cutoff) -or (-not $_.LastLogonDate -and $_.WhenCreated -lt $cutoff)
} | Select-Object $compCols
Add-Finding 'Media' 'Equipos' "Equipos habilitados sin contacto con el dominio en $InactiveDays dias" $inactiveComp 'Equipos-Inactivos' `
    -Fix 'Verificar, deshabilitar y mover a una OU de bajas; eliminar tras el periodo de retencion.'

$obsolete = $enabledComputers | Where-Object { $_.OperatingSystem -match 'Windows (XP|Vista|7|8|8\.1)( |$)|Server (2000|2003|2008|2012)|Windows 2000' } | Select-Object $compCols
Add-Finding 'Alta' 'Equipos' 'Equipos con sistema operativo sin soporte' $obsolete 'Equipos-SO-SinSoporte' `
    -Mitre 'T1190, T1210' -Fix 'Actualizar o aislar en un segmento de red restringido hasta su retiro.'
$win10 = $enabledComputers | Where-Object { $_.OperatingSystem -match '^Windows 10' } | Select-Object $compCols
Add-Finding 'Media' 'Equipos' 'Equipos con Windows 10 (fin de soporte 14/10/2025, salvo ESU)' $win10 'Equipos-Windows10' `
    -Fix 'Migrar a Windows 11 o confirmar que estan cubiertos por ESU.'

$uncComp = $enabledComputers | Where-Object { $_.TrustedForDelegation -and $dcDns -notcontains $_.DistinguishedName } | Select-Object $compCols
Add-Finding 'Alta' 'Delegacion' 'Equipos (no DC) con delegacion sin restricciones' $uncComp 'Equipos-DelegacionSinRestriccion' `
    -Mitre 'T1558, T1187' -Fix 'Cambiar a delegacion restringida hacia los SPN necesarios.'

if ($hasRbcd) {
    $rbcd = $computers | Where-Object { $_.'msDS-AllowedToActOnBehalfOfOtherIdentity' } | Select-Object $compCols
    Add-Finding 'Media' 'Delegacion' 'Equipos con delegacion basada en recursos (RBCD) configurada: revisar' $rbcd 'Equipos-RBCD' `
        -Mitre 'T1134' -Fix 'Confirmar que cada RBCD es legitimo y documentado; eliminar los desconocidos.'
}

$stalePwd = $enabledComputers | Where-Object { $_.PasswordLastSet -and $_.PasswordLastSet -lt $now.AddDays(-60) -and $_.LastLogonDate -gt $cutoff } | Select-Object $compCols
Add-Finding 'Baja' 'Equipos' 'Equipos activos que no rotan su contrasena de maquina (>60 dias)' $stalePwd 'Equipos-PwdMaquinaSinRotar' `
    -Fix 'Revisar la politica DisablePasswordChange y la relacion de confianza del equipo.'

$enabledNonDc = @($enabledComputers | Where-Object { $dcDns -notcontains $_.DistinguishedName }).Count
$lapsCount = 0
if (-not $hasLegacyLaps -and -not $hasWinLaps) {
    Add-Finding 'Alta' 'LAPS' 'LAPS no desplegado (esquema sin atributos de LAPS)' -Count 1 -Mitre 'T1078.003, T1550.002 (Pass-the-Hash)' `
        -Fix 'Desplegar Windows LAPS: Update-LapsADSchema, permisos sobre las OUs y GPO de Windows LAPS.'
} else {
    $noLaps = $enabledComputers | Where-Object {
        $dcDns -notcontains $_.DistinguishedName -and
        -not ($hasLegacyLaps -and $_.'ms-Mcs-AdmPwdExpirationTime') -and
        -not ($hasWinLaps -and $_.'msLAPS-PasswordExpirationTime')
    } | Select-Object $compCols
    $lapsCount = $enabledNonDc - @($noLaps).Count
    Add-Finding 'Alta' 'LAPS' 'Equipos sin contrasena de LAPS (falso positivo posible si la cuenta no puede leer el atributo)' $noLaps 'Equipos-SinLAPS' `
        -Mitre 'T1550.002' -Fix 'Extender la GPO de Windows LAPS a las OUs de estos equipos.'
}

# ---------------------------------------------------------------- Grupos vacios
$emptyGroups = Get-ADGroup -Filter * -Properties Member, WhenCreated |
    Where-Object { $_.Member.Count -eq 0 -and $_.DistinguishedName -notmatch 'CN=Builtin,|CN=Users,' } |
    Select-Object Name, GroupScope, GroupCategory, WhenCreated, DistinguishedName
Add-Finding 'Baja' 'Grupos' 'Grupos vacios (posibles restos)' $emptyGroups 'Grupos-Vacios' -Fix 'Revisar y eliminar los que no tengan uso.'

# ---------------------------------------------------------------- GPOs y SYSVOL
Write-Host '[6/8] GPOs y SYSVOL...' -ForegroundColor Cyan
if ($gpAvailable) {
    $gpos = @(Get-GPO -All -Domain $domain.DNSRoot)
    $gpoRows = foreach ($g in $gpos) {
        [xml]$x = Get-GPOReport -Guid $g.Id -ReportType Xml -Domain $domain.DNSRoot
        $links = @($x.GPO.LinksTo | Where-Object { $_ })
        [pscustomobject]@{
            Nombre      = $g.DisplayName
            Estado      = $g.GpoStatus
            Creada      = $g.CreationTime
            Modificada  = $g.ModificationTime
            NumEnlaces  = $links.Count
            Enlaces     = ($links | ForEach-Object { "$($_.SOMPath) [Enabled=$($_.Enabled)]" }) -join '; '
            Id          = $g.Id
        }
    }
    $gpoRows = @($gpoRows)
    $gpoRows | Export-Csv (Join-Path $OutputPath 'Inventario-GPOs.csv') -NoTypeInformation -Encoding UTF8
    Get-GPOReport -All -ReportType Html -Domain $domain.DNSRoot -Path (Join-Path $OutputPath 'GPO-Informe-Completo.html')

    Add-Finding 'Baja' 'GPO' 'GPOs sin vincular' ($gpoRows | Where-Object NumEnlaces -eq 0) 'GPO-SinVincular' `
        -Fix 'Hacer copia (Backup-GPO) y eliminar las que no se usen.'
    Add-Finding 'Baja' 'GPO' 'GPOs con toda la configuracion deshabilitada' ($gpoRows | Where-Object { $_.Estado -eq 'AllSettingsDisabled' }) 'GPO-Deshabilitadas' `
        -Fix 'Eliminar o documentar por que existen.'
}

$sysvol = "\\$($domain.DNSRoot)\SYSVOL\$($domain.DNSRoot)"
$cpw = Get-ChildItem -Path "$sysvol\Policies" -Recurse -Include Groups.xml, Services.xml, ScheduledTasks.xml, DataSources.xml, Drives.xml, Printers.xml -ErrorAction SilentlyContinue |
    Select-String -Pattern 'cpassword="[^"]+"' | Select-Object Path, LineNumber
Add-Finding 'Critica' 'SYSVOL' 'Contrasenas GPP (cpassword) en SYSVOL: descifrables por cualquier usuario' $cpw 'SYSVOL-cpassword' `
    -Mitre 'T1552.006' -Fix 'Eliminar esas preferencias de GPO y cambiar INMEDIATAMENTE las contrasenas de las cuentas afectadas (MS14-025).'

$scriptHits = Get-ChildItem -Path $sysvol -Recurse -Include *.bat, *.cmd, *.ps1, *.vbs, *.kix -ErrorAction SilentlyContinue |
    Select-String -Pattern 'password|passwd|pwd\s*=|/user:|net use .* /u' | Select-Object Path, LineNumber |
    Sort-Object Path, LineNumber -Unique
Add-Finding 'Alta' 'SYSVOL' 'Scripts en SYSVOL con posibles credenciales (revisar manualmente; el CSV no incluye el texto)' $scriptHits 'SYSVOL-ScriptsCredenciales' `
    -Mitre 'T1552.001' -Fix 'Eliminar credenciales de los scripts y cambiar las contrasenas expuestas.'

# ---------------------------------------------------------------- Controladores de dominio (remoto)
Write-Host '[7/8] Configuracion de los DCs...' -ForegroundColor Cyan
if (-not $SkipDCChecks) {
    $dcScript = {
        function Get-Reg($Path, $Name) { try { (Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop).$Name } catch { $null } }
        $smb = Get-SmbServerConfiguration
        $os  = Get-CimInstance Win32_OperatingSystem
        $sp  = Get-Service Spooler -ErrorAction SilentlyContinue
        $hf  = Get-HotFix | Where-Object InstalledOn | Sort-Object InstalledOn -Descending | Select-Object -First 1
        [pscustomobject]@{
            SO                        = $os.Caption
            UltimoArranque            = $os.LastBootUpTime
            UltimoParche              = if ($hf) { $hf.InstalledOn } else { $null }
            SMB1                      = $smb.EnableSMB1Protocol
            SMBFirmaObligatoria       = $smb.RequireSecuritySignature
            LDAPServerIntegrity       = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Parameters' 'LDAPServerIntegrity'
            LdapEnforceChannelBinding = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Parameters' 'LdapEnforceChannelBinding'
            LmCompatibilityLevel      = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' 'LmCompatibilityLevel'
            RunAsPPL                  = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' 'RunAsPPL'
            SpoolerEstado             = if ($sp) { $sp.Status.ToString() } else { 'NoInstalado' }
        }
    }
    $dcRows = foreach ($dc in $dcs) {
        try {
            $r = Invoke-Command -ComputerName $dc.HostName -ScriptBlock $dcScript
            $r | Select-Object @{ n = 'DC'; e = { $dc.Name } }, SO, UltimoArranque, UltimoParche, SMB1, SMBFirmaObligatoria,
                LDAPServerIntegrity, LdapEnforceChannelBinding, LmCompatibilityLevel, RunAsPPL, SpoolerEstado
        } catch { Write-Warning "No se pudo consultar $($dc.HostName): $($_.Exception.Message)" }
    }
    $dcRows = @($dcRows)
    if ($dcRows.Count -gt 0) {
        $dcRows | Export-Csv (Join-Path $OutputPath 'DCs-Configuracion.csv') -NoTypeInformation -Encoding UTF8
        Add-Finding 'Alta' 'DCs' 'SMBv1 habilitado en DCs' ($dcRows | Where-Object SMB1) 'DCs-SMB1' -Mitre 'T1210' `
            -Fix 'Set-SmbServerConfiguration -EnableSMB1Protocol $false y desinstalar la caracteristica.'
        Add-Finding 'Alta' 'DCs' 'Firma SMB no obligatoria en DCs' ($dcRows | Where-Object { -not $_.SMBFirmaObligatoria }) 'DCs-SinFirmaSMB' `
            -Mitre 'T1557' -Fix "GPO: 'Microsoft network server: Digitally sign communications (always)' = Enabled."
        Add-Finding 'Media' 'DCs' 'Firma LDAP no obligatoria (LDAPServerIntegrity distinto de 2)' ($dcRows | Where-Object { $_.LDAPServerIntegrity -ne 2 }) 'DCs-SinFirmaLDAP' `
            -Mitre 'T1557' -Fix "GPO: 'Domain controller: LDAP server signing requirements' = Require signing (auditar antes eventos 2889)."
        Add-Finding 'Media' 'DCs' 'LDAP channel binding no forzado' ($dcRows | Where-Object { $_.LdapEnforceChannelBinding -ne 2 }) 'DCs-SinChannelBinding' `
            -Mitre 'T1557' -Fix 'LdapEnforceChannelBinding = 2 tras auditar clientes incompatibles.'
        Add-Finding 'Media' 'DCs' 'LmCompatibilityLevel menor que 5 (permite LM/NTLMv1)' ($dcRows | Where-Object { $_.LmCompatibilityLevel -lt 5 }) 'DCs-NTLMv1' `
            -Mitre 'T1557.001' -Fix "GPO: 'Network security: LAN Manager authentication level' = Send NTLMv2 response only. Refuse LM & NTLM."
        Add-Finding 'Media' 'DCs' 'LSA Protection (RunAsPPL) no habilitada' ($dcRows | Where-Object { $_.RunAsPPL -notin 1, 2 }) 'DCs-SinRunAsPPL' `
            -Mitre 'T1003.001' -Fix 'HKLM\SYSTEM\CurrentControlSet\Control\Lsa\RunAsPPL = 1 (probar compatibilidad de drivers/agentes).'
        Add-Finding 'Alta' 'DCs' 'Servicio Print Spooler en ejecucion en DCs' ($dcRows | Where-Object { $_.SpoolerEstado -eq 'Running' }) 'DCs-Spooler' `
            -Mitre 'T1187 (coercion), CVE-2021-34527' -Fix 'Detener y deshabilitar Spooler en todos los DCs por GPO.'
        Add-Finding 'Alta' 'DCs' 'DCs sin parches en los ultimos 60 dias' ($dcRows | Where-Object { -not $_.UltimoParche -or $_.UltimoParche -lt $now.AddDays(-60) }) 'DCs-SinParches' `
            -Mitre 'T1210' -Fix 'Aplicar las actualizaciones acumulativas mensuales en los DCs.'
    }
}

if (Get-Command repadmin -ErrorAction SilentlyContinue) {
    repadmin /replsummary | Out-File (Join-Path $OutputPath 'Replicacion-Resumen.txt') -Encoding UTF8
}

# ---------------------------------------------------------------- Resumen
Write-Host '[8/8] Generando resumen...' -ForegroundColor Cyan
$sevOrder = @{ 'Critica' = 0; 'Alta' = 1; 'Media' = 2; 'Baja' = 3; 'Info' = 4 }
$sorted = @($findings | Sort-Object { $sevOrder[$_.Severidad] }, Categoria)
$sorted | Select-Object * -ExcludeProperty Datos | Export-Csv (Join-Path $OutputPath 'Hallazgos.csv') -NoTypeInformation -Encoding UTF8

$stats = [pscustomobject]@{
    Dominio              = $domain.DNSRoot
    NivelDominio         = $domain.DomainMode
    NivelBosque          = $forest.ForestMode
    DCs                  = $dcs.Count
    Usuarios             = $users.Count
    UsuariosHabilitados  = $enabledUsers.Count
    Equipos              = $computers.Count
    EquiposHabilitados   = $enabledComputers.Count
    CuentasPrivilegiadas = $privUsers.Count
    Fecha                = $now.ToString('yyyy-MM-dd HH:mm')
}
$metrics = [pscustomobject]@{
    UsuariosHabilitados = $enabledUsers.Count
    UsuariosInactivos   = @($inactiveUsers).Count
    EquiposHabilitados  = $enabledComputers.Count
    EquiposInactivos    = @($inactiveComp).Count
    EquiposNoDC         = $enabledNonDc
    EquiposConLaps      = $lapsCount
    EquiposSoSinSoporte = @($obsolete).Count + @($win10).Count
    DomainAdmins        = $daUsers.Count
    KrbtgtDias          = $krbAge
    DiasInactividad     = $InactiveDays
}
New-ADExecutiveReport -Findings $sorted -Stats $stats -Metrics $metrics -Path (Join-Path $OutputPath 'Resumen.html') -HistorialPath $HistorialPath

Write-Host ''
Write-Host "Auditoria completada: $OutputPath" -ForegroundColor Green
$sorted | Group-Object Severidad | Sort-Object { $sevOrder[$_.Name] } | ForEach-Object { Write-Host ("  {0,-8} {1}" -f $_.Name, $_.Count) }