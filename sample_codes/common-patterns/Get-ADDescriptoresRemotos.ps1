<#
.SYNOPSIS
  Busca permisos de administracion remota concedidos a cuentas ajenas en DC y servidores.
.DESCRIPTION
  Solo lectura. Un atacante con privilegios puede dejar acceso sin tocar ningun grupo, cambiando el
  descriptor de seguridad de PowerShell Remoting, de WMI o de claves del Registro. Este script lista
  las entradas que no son de las identidades habituales. No interpreta intenciones: contrastar con el
  equipo que administra el servidor (supervision, copias y agentes piden estos permisos a veces).
.EXAMPLE
  Get-ADDomainController -Filter * | ForEach-Object HostName | .\Get-ADDescriptoresRemotos.ps1 | Format-Table -AutoSize
#>
#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory, ValueFromPipeline)][string[]]$Equipo)

begin {
    $lectura = {
        $filas = New-Object System.Collections.Generic.List[object]
        try {
            foreach ($c in Get-PSSessionConfiguration -ErrorAction Stop) { $filas.Add(@{ Origen = 'PowerShell Remoting'; Objeto = $c.Name; Sddl = $c.SecurityDescriptorSddl }) }
        } catch { $filas.Add(@{ Origen = 'PowerShell Remoting'; Objeto = '*'; Error = $_.Exception.Message }) }

        foreach ($ns in 'root', 'root\cimv2') {
            try {
                $sd = (Invoke-CimMethod -Namespace $ns -ClassName __SystemSecurity -MethodName GetSecurityDescriptor -ErrorAction Stop).Descriptor
                foreach ($a in $sd.DACL) { $filas.Add(@{ Origen = 'WMI'; Objeto = $ns; Sid = $a.Trustee.SIDString; Derechos = '0x{0:X}' -f [int64]$a.AccessMask; Permite = $a.AceType -eq 0 }) }
            } catch { $filas.Add(@{ Origen = 'WMI'; Objeto = $ns; Error = $_.Exception.Message }) }
        }

        $claves = 'SYSTEM\CurrentControlSet\Control\SecurePipeServers\winreg', 'SYSTEM\CurrentControlSet\Control\Lsa\JD',
            'SYSTEM\CurrentControlSet\Control\Lsa\Skew1', 'SYSTEM\CurrentControlSet\Control\Lsa\GBG', 'SYSTEM\CurrentControlSet\Control\Lsa\Data'
        foreach ($k in $claves) {
            try { $filas.Add(@{ Origen = 'Registro'; Objeto = $k; Sddl = (Get-Acl -LiteralPath "HKLM:\$k" -ErrorAction Stop).Sddl }) }
            catch { $filas.Add(@{ Origen = 'Registro'; Objeto = $k; Error = $_.Exception.Message }) }
        }
        $filas.ToArray()
    }
    # Alias SDDL y SID habituales: SYSTEM, administradores, servicios locales y de red, TrustedInstaller,
    # Creator Owner, Administradores de acceso remoto y operadores integrados
    $alias = @{ SY = 'S-1-5-18'; BA = 'S-1-5-32-544'; LS = 'S-1-5-19'; NS = 'S-1-5-20'; CO = 'S-1-3-0'; IU = 'S-1-5-4'; RM = 'S-1-5-32-580'
        WD = 'S-1-1-0'; AU = 'S-1-5-11'; BU = 'S-1-5-32-545'; AN = 'S-1-5-7'; BO = 'S-1-5-32-551'; NU = 'S-1-5-2'; AC = 'S-1-15-2-1'; LU = 'S-1-5-32-559'; MU = 'S-1-5-32-558'; OW = 'S-1-3-4' }
    $normales = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-19', 'S-1-5-20', 'S-1-3-0', 'S-1-3-4', 'S-1-5-4', 'S-1-5-32-580')
    $amplios  = @('S-1-1-0', 'S-1-5-11', 'S-1-5-32-545', 'S-1-5-7', 'S-1-5-2')
    # Lectura basica que Windows concede de fabrica en WMI a estos grupos: habilitar, ejecutar y escribir proveedor
    $wmiBase = 0x13

    function Get-Severidad([string]$Origen, [string]$Sid, [string]$Derechos) {
        if ($Sid -in $normales) { return }
        if ($Sid -in $amplios) {
            if ($Origen -eq 'WMI' -and ([Convert]::ToInt64($Derechos, 16) -band (-bnot $wmiBase)) -eq 0) { return }
            if ($Origen -eq 'Registro' -and $Derechos -in 'KR', 'GR', '0x20019') { return }
            return 'Alta'
        }
        if ($Sid -match '^S-1-5-21-') { return 'Alta' }
        if ($Sid -match '^S-1-(5-80|5-32|15)-') { return 'Baja' }
        'Media'
    }
    function Get-Hallazgo([string]$Nombre, $Fila, [string]$Sid, [string]$Derechos, [string]$Severidad) {
        $quien = try { ([System.Security.Principal.SecurityIdentifier]$Sid).Translate([System.Security.Principal.NTAccount]).Value } catch { '(no resuelto)' }
        [pscustomobject]@{ Equipo = $Nombre; Severidad = $Severidad; Origen = $Fila.Origen; Objeto = $Fila.Objeto; SID = $Sid; Identidad = $quien; Derechos = $Derechos }
    }
}
process {
    foreach ($e in $Equipo) {
        try { $datos = @(Invoke-Command -ComputerName $e -ScriptBlock $lectura -ErrorAction Stop) }
        catch { Write-Warning "${e}: $($_.Exception.Message)"; continue }
        foreach ($f in $datos) {
            if ($f.Error) { Write-Warning "$e $($f.Origen) $($f.Objeto): $($f.Error)"; continue }
            if ($f.Sid) {
                if (-not $f.Permite) { continue }
                $sev = Get-Severidad $f.Origen $f.Sid $f.Derechos
                if ($sev) { Get-Hallazgo $e $f $f.Sid $f.Derechos $sev }
                continue
            }
            # Solo la DACL: lo que sigue a S: es auditoria
            $dacl = [regex]::Match("$($f.Sddl)", 'D:[^(]*((?:\([^)]*\))*)').Groups[1].Value
            foreach ($m in [regex]::Matches($dacl, '\(([^;]*);([^;]*);([^;]*);[^;]*;[^;]*;([^;)]*)')) {
                if ($m.Groups[1].Value -notin 'A', 'OA') { continue }
                $sid = $m.Groups[4].Value
                if ($alias.ContainsKey($sid)) { $sid = $alias[$sid] }
                $sev = Get-Severidad $f.Origen $sid $m.Groups[3].Value
                if ($sev) { Get-Hallazgo $e $f $sid $m.Groups[3].Value $sev }
            }
        }
    }
}
