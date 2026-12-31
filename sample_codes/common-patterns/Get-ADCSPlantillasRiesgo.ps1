<#
.SYNOPSIS
  Plantillas de certificado publicadas con condiciones tipo ESC1 a ESC4, ESC9, ESC13, ESC15 y ESC17.
.DESCRIPTION
  Solo lectura de la particion Configuracion. Es un filtro inicial: solo considera permisos dados a
  grupos amplios, no resuelve el anidamiento y no consulta la CA (ESC6, ESC7, ESC8, ESC11, ESC16).
  ESC15 solo aplica si la CA no tiene el parche de CVE-2024-49019.
.PARAMETER ObjetosPKI
  En lugar de plantillas, revisa los permisos de los demas objetos de PKI en AD (ESC5).
.EXAMPLE
  .\Get-ADCSPlantillasRiesgo.ps1 | Format-Table -AutoSize
.EXAMPLE
  .\Get-ADCSPlantillasRiesgo.ps1 -ObjetosPKI
#>
#Requires -Version 5.1
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param([switch]$IncluirTodas, [switch]$ObjetosPKI)

$ErrorActionPreference = 'Stop'
$cfg  = (Get-ADRootDSE).configurationNamingContext
$pks  = "CN=Public Key Services,CN=Services,$cfg"
$cas  = @(Get-ADObject -SearchBase "CN=Enrollment Services,$pks" -LDAPFilter '(objectClass=pKIEnrollmentService)' -Properties certificateTemplates)
$sids = @((Get-ADForest).Domains | ForEach-Object { (Get-ADDomain -Identity $_ -Server $_).DomainSID.Value })

# Everyone, Anonymous, Authenticated Users, BUILTIN\Users, Domain Users, Domain Guests, Domain Computers
$amplios  = @('S-1-1-0', 'S-1-5-7', 'S-1-5-11', 'S-1-5-32-545') + @($sids | ForEach-Object { "$_-513"; "$_-514"; "$_-515" })
$ekuAuth  = '1.3.6.1.5.5.7.3.2', '1.3.6.1.4.1.311.20.2.2', '1.3.6.1.5.2.3.4'
$ekuAny   = '2.5.29.37.0'
$ekuAgent = '1.3.6.1.4.1.311.20.2.1'
$ekuServ  = '1.3.6.1.5.5.7.3.1'
$enroll   = '0e10c968-78fb-11d2-90d4-00c04f79dc55'
$vacio    = '00000000-0000-0000-0000-000000000000'
$GenericAll = 0xF01FF; $ExtendedRight = 0x100   # ActiveDirectoryRights como enteros
$Edicion    = 0x20 -bor 0x40000 -bor 0x80000    # WriteProperty, WriteDacl, WriteOwner

function Get-Entero($Valor) { [int64]($Valor | Select-Object -First 1) }   # vacio = 0

function Get-EdicionAmplia($Descriptor) {
    # SID de grupos amplios que pueden modificar el objeto, incluido el propietario
    $propietario = $Descriptor.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
    @(
        if ($propietario -in $amplios) { $propietario }
        $Descriptor.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | Where-Object {
            $_.AccessControlType -eq 'Allow' -and $_.IdentityReference.Value -in $amplios -and ([int]$_.ActiveDirectoryRights -band $Edicion)
        } | ForEach-Object { $_.IdentityReference.Value }
    ) | Sort-Object -Unique
}

if ($ObjetosPKI) {
    foreach ($o in Get-ADObject -SearchBase $pks -LDAPFilter '(!(objectClass=pKICertificateTemplate))' -Properties nTSecurityDescriptor) {
        $quien = Get-EdicionAmplia $o.nTSecurityDescriptor
        if ($quien) { [pscustomobject]@{ Objeto = $o.Name; Clase = $o.ObjectClass; Riesgo = 'ESC5'; EdicionAmpliaSID = $quien -join ', '; DN = $o.DistinguishedName } }
    }
    return
}

# Directivas de emision vinculadas a un grupo (ESC13): OID -> grupo
$oidGrupo = @{}
Get-ADObject -SearchBase "CN=OID,$pks" -LDAPFilter '(msDS-OIDToGroupLink=*)' -Properties 'msPKI-Cert-Template-OID', 'msDS-OIDToGroupLink' |
    ForEach-Object { $oidGrupo[[string]$_.'msPKI-Cert-Template-OID'] = [string]$_.'msDS-OIDToGroupLink' }

$plantillas = Get-ADObject -SearchBase "CN=Certificate Templates,$pks" -LDAPFilter '(objectClass=pKICertificateTemplate)' `
    -Properties displayName, pKIExtendedKeyUsage, 'msPKI-Certificate-Name-Flag', 'msPKI-Enrollment-Flag', 'msPKI-RA-Signature', 'msPKI-Template-Schema-Version', 'msPKI-Certificate-Policy', nTSecurityDescriptor

foreach ($t in $plantillas) {
    $publicada = @($cas | Where-Object { $_.certificateTemplates -contains $t.Name } | ForEach-Object Name)
    if (-not $publicada -and -not $IncluirTodas) { continue }

    $eku        = @($t.pKIExtendedKeyUsage)
    $sujeto     = [bool]((Get-Entero $t.'msPKI-Certificate-Name-Flag') -band 0x1)
    $sanPedido  = [bool]((Get-Entero $t.'msPKI-Certificate-Name-Flag') -band 0x10000)
    $aprobacion = [bool]((Get-Entero $t.'msPKI-Enrollment-Flag') -band 0x2)
    $firmas     = Get-Entero $t.'msPKI-RA-Signature'
    $sinEku     = -not ($eku | Where-Object { $_ })
    $cualquiera = $sinEku -or ($eku -contains $ekuAny)
    $autentica  = $cualquiera -or [bool]($eku | Where-Object { $_ -in $ekuAuth })

    $inscriben = $t.nTSecurityDescriptor.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | Where-Object {
        $_.AccessControlType -eq 'Allow' -and $_.IdentityReference.Value -in $amplios -and (
            (([int]$_.ActiveDirectoryRights -band $GenericAll) -eq $GenericAll) -or
            (([int]$_.ActiveDirectoryRights -band $ExtendedRight) -and "$($_.ObjectType)" -in $enroll, $vacio))
    } | ForEach-Object { $_.IdentityReference.Value } | Sort-Object -Unique

    $edita      = Get-EdicionAmplia $t.nTSecurityDescriptor
    $sinExtSid  = [bool]((Get-Entero $t.'msPKI-Enrollment-Flag') -band 0x80000)   # CT_FLAG_NO_SECURITY_EXTENSION
    $grupos     = @($t.'msPKI-Certificate-Policy' | Where-Object { $_ -and $oidGrupo.ContainsKey([string]$_) } | ForEach-Object { $oidGrupo[[string]$_] })
    $pideSujeto = $sujeto -or $sanPedido

    $sinFreno = -not $aprobacion -and $firmas -eq 0
    $riesgo = @(
        if ($inscriben -and $sinFreno -and $autentica -and $pideSujeto) { 'ESC1' }
        if ($inscriben -and $sinFreno -and $cualquiera) { 'ESC2' }
        if ($inscriben -and $sinFreno -and $eku -contains $ekuAgent) { 'ESC3' }
        if ($edita) { 'ESC4' }
        if ($inscriben -and $sinFreno -and $autentica -and $sinExtSid) { 'ESC9' }
        if ($inscriben -and $sinFreno -and $autentica -and $grupos) { 'ESC13' }
        if ($inscriben -and $sinFreno -and $sujeto -and (Get-Entero $t.'msPKI-Template-Schema-Version') -eq 1) { 'ESC15' }
        if ($inscriben -and $sinFreno -and $pideSujeto -and $eku -contains $ekuServ) { 'ESC17' }
    )
    if (-not $riesgo -and -not $IncluirTodas) { continue }

    [pscustomobject]@{
        Plantilla             = $t.Name
        Nombre                = $t.displayName
        Riesgo                = $riesgo -join ', '
        PublicadaEn           = $publicada -join ', '
        SujetoEnSolicitud     = $pideSujeto
        Autenticacion         = $autentica
        AprobacionRequerida   = $aprobacion
        FirmasRequeridas      = $firmas
        InscripcionAmpliaSID  = $inscriben -join ', '
        EdicionAmpliaSID      = $edita -join ', '
        GrupoVinculado        = $grupos -join '; '
    }
}
