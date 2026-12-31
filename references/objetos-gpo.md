# Usuarios, grupos, OU, delegación y GPO

## Buscar bien

```powershell
Get-ADUser -LDAPFilter '(&(objectCategory=person)(objectClass=user)(!(userAccountControl:1.2.840.113556.1.4.803:=2)))' -Properties mail
Search-ADAccount -AccountInactive -TimeSpan 90.00:00:00 -UsersOnly
Search-ADAccount -LockedOut
```

- `lastLogon` no se replica (uno por DC). `lastLogonTimestamp` (`LastLogonDate`) sí, con hasta unos 14 días de retraso: sirve para inactividad, no para "último acceso exacto".
- Pertenencia anidada en servidor: `(memberOf:1.2.840.113556.1.4.1941:=<DN del grupo>)`. No incluye el grupo primario.
- `Get-ADGroupMember` falla con más de 5000 miembros y con algunas entidades externas huérfanas; usa el atributo `member`.

### userAccountControl

| Bit | Valor | Significado |
|-----|-------|-------------|
| ACCOUNTDISABLE | 2 | Deshabilitada |
| PASSWD_NOTREQD | 32 | Puede tener contraseña vacía |
| ENCRYPTED_TEXT_PWD_ALLOWED | 128 | Cifrado reversible |
| DONT_EXPIRE_PASSWORD | 65536 | No caduca |
| SMARTCARD_REQUIRED | 262144 | Tarjeta inteligente |
| TRUSTED_FOR_DELEGATION | 524288 | Delegación sin restricciones |
| NOT_DELEGATED | 1048576 | Sensible, no delegable |
| USE_DES_KEY_ONLY | 2097152 | Solo DES |
| DONT_REQ_PREAUTH | 4194304 | Sin preautenticación (AS-REP) |
| TRUSTED_TO_AUTH_FOR_DELEGATION | 16777216 | Transición de protocolo |

## Grupos

| Ámbito | Miembros | Permisos en |
|--------|----------|-------------|
| Dominio local | Cualquier dominio de confianza | Su dominio |
| Global | Su dominio | Todo el bosque y confianzas |
| Universal | Todo el bosque | Todo el bosque y confianzas |

Patrón AGDLP: cuentas en grupos **G**lobales por rol, estos en grupos de **D**ominio **L**ocal por recurso, y el permiso (**P**) al grupo local. Cada grupo con propietario (`managedBy`) y descripción de su propósito.

## OU y delegación

- Diseña las OU por delegación y GPO, no por organigrama; cinco niveles o menos es lo habitual.
- `CN=Users` y `CN=Computers` son contenedores: no admiten GPO vinculadas. Redirige los objetos nuevos con `redirusr` y `redircmp`.
- Delega tareas concretas a grupos sobre una OU con el asistente de delegación o `dsacls`; no uses Account Operators.
- `ms-DS-MachineAccountQuota` vale 10 por defecto: cualquier usuario autenticado puede unir 10 equipos. Valor recomendado 0, con delegación explícita de la unión al dominio.

```powershell
(Get-ADObject (Get-ADDomain).DistinguishedName -Properties 'ms-DS-MachineAccountQuota').'ms-DS-MachineAccountQuota'
(Get-ADOrganizationalUnit 'OU=Servidores,DC=contoso,DC=com' -Properties nTSecurityDescriptor).nTSecurityDescriptor.Access |
  Where-Object { -not $_.IsInherited } | Select-Object IdentityReference, ActiveDirectoryRights, ObjectType, AccessControlType
```

## Directivas de contraseña

- Las de dominio solo se aplican desde una GPO vinculada a la raíz; en una OU solo afectan a cuentas locales.
- PSO (detalladas): se asignan a usuarios o grupos globales de seguridad, no a OU. Gana la menor precedencia; una PSO directa sobre el usuario gana a la del grupo.

```powershell
Get-ADDefaultDomainPasswordPolicy
Get-ADFineGrainedPasswordPolicy -Filter * | Sort-Object Precedence
Get-ADUserResultantPasswordPolicy -Identity admin.juan     # vacío = aplica la del dominio
# Cambio:
New-ADFineGrainedPasswordPolicy -Name PSO-Admins -Precedence 10 -MinPasswordLength 16 -PasswordHistoryCount 24 -ComplexityEnabled $true -ReversibleEncryptionEnabled $false -LockoutThreshold 10 -LockoutDuration 0.00:30:00 -LockoutObservationWindow 0.00:30:00 -MaxPasswordAge 180.00:00:00
Add-ADFineGrainedPasswordPolicySubject -Identity PSO-Admins -Subjects GG-Admins-T0
```

## GPO

- Orden: local, sitio, dominio, OU (gana la última). `Enforced` gana a todo; `Block Inheritance` no frena una `Enforced`.
- Actualización: 90 minutos más hasta 30 aleatorios; 5 minutos en DC.
- El equipo necesita **Lectura** aunque el filtro sea por usuario (MS16-072): deja a Usuarios autenticados o Equipos del dominio con lectura.
- Loopback (`Merge`/`Replace`) aplica la parte de usuario según el equipo: servidores RDS y quioscos.
- No edites Default Domain Policy (salvo contraseñas, bloqueo y Kerberos) ni Default Domain Controllers Policy (salvo derechos de usuario y auditoría): crea GPO aparte.
- Almacén central: `\\contoso.com\SYSVOL\contoso.com\Policies\PolicyDefinitions`.
- Quien edita una GPO vinculada a los DC controla Tier 0: audita sus permisos igual que Domain Admins.

```powershell
Get-GPOReport -All -ReportType Html -Path .\GPO.html
Backup-GPO -All -Path D:\RespaldoGPO
Get-GPResultantSetOfPolicy -Computer PC01 -User CONTOSO\ana -ReportType Html -Path .\rsop.html
Get-GPInheritance -Target 'OU=Servidores,DC=contoso,DC=com'
gpresult /h gp.html /f
```

Flujo de cambio: copia de la GPO, OU o grupo piloto, `gpresult`, ampliar, documentar. Líneas base: Security Compliance Toolkit de Microsoft, que se comparan con Policy Analyzer.

`cpassword` en XML de SYSVOL (MS14-025) es una contraseña legible por cualquier usuario del dominio: borra el elemento **y** cambia la contraseña.
