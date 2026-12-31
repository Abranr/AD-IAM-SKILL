# Protección de credenciales en Windows

Qué impide que una credencial se robe de la memoria, se reutilice o se retransmita. Verificado en Learn el 2026-12-22. Estado de los equipos: `Test-ADProteccionCredenciales.ps1`.

## Qué frena cada control

| Control | Robo de memoria | Pass-the-Hash | Retransmisión NTLM | Reutilizar admin local |
|---------|:---:|:---:|:---:|:---:|
| Credential Guard | Sí (dominio) | Dificulta | No | No |
| LSA protegida | Dificulta | — | No | No |
| Protected Users | Reduce lo guardado | Sí: sin NTLM | Sí, para sus miembros | No |
| Windows LAPS | — | Limita el alcance | No | **Sí** |
| Firma SMB, firma y channel binding de LDAP, EPA | — | — | **Sí** | — |
| Directivas y silos de autenticación | — | Limita desde dónde | — | — |

Ninguno sustituye a no escribir una credencial de Tier 0 fuera de Tier 0.

## Credential Guard

- Activo por defecto desde Windows 11 22H2 y Server 2025 en equipos unidos a un dominio que cumplan requisitos y **no sean DC**. Sin bloqueo UEFI. Si se deshabilitó antes de actualizar, sigue deshabilitado.
- Licencia de cliente: Enterprise o Education. En VM: Hyper-V de generación 2.
- Protege hashes NTLM y TGT de dominio. No protege la SAM ni la base de AD.
- **No recomendado en DC**: no aporta y puede romper aplicaciones. Tampoco lo admite Exchange.
- Rompe lo que necesite DES, delegación sin restricciones, extraer TGT o NTLMv1.
- Comprobar: `(Get-CimInstance Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard).SecurityServicesRunning` contiene `1`. Ver `LsaIso.exe` en el administrador de tareas no es prueba.
- `LsaCfgFlags` en `HKLM\SYSTEM\CurrentControlSet\Control\Lsa`: 1 con bloqueo UEFI, 2 sin él, 0 deshabilitado. Borrar el valor puede no deshabilitarlo.

## LSA protegida (`RunAsPPL`)

- GPO: Configuración del equipo > Plantillas administrativas > Sistema > Autoridad de seguridad local > *Configures LSASS to run as a protected process*.
- Valor 1 con bloqueo UEFI; 2 sin él (solo se respeta desde Windows 11 22H2).
- Por defecto en instalaciones **nuevas** de Windows 11 22H2 o posterior, unidas a la empresa y compatibles con HVCI. Una actualización desde otra versión no la activa.

Orden: auditar, corregir complementos, activar con valor 2 en piloto y, al final, valorar el bloqueo.

| Evento | Registro | Significado |
|--------|----------|-------------|
| 3065, 3066 | CodeIntegrity/Operational | En auditoría: complemento que **se bloquearía** |
| 3033, 3063 | CodeIntegrity/Operational | Complemento bloqueado |
| 12 (Wininit) | System | LSASS arrancó protegido: la única confirmación |

La auditoría se activa con `AuditLevel=8` en `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\LSASS.exe` y ya viene activa desde Windows 11 22H2. Con bloqueo UEFI, cambiar el Registro no la desactiva: hace falta la herramienta de exclusión de Microsoft. Suelen fallar filtros de contraseñas, lectores de tarjeta y VPN antiguos.

## RDP sin dejar la credencial

| | RDP normal | Remote Credential Guard | Restricted Admin |
|--|-----------|-------------------------|------------------|
| Deja credenciales en el destino | Sí | No | No |
| Saltar desde ahí a otro equipo como tú | Sí | Sí | No (sale como el equipo) |
| Protocolo | Cualquiera | **Solo Kerberos** | Cualquiera |
| Exige ser administrador del destino | No | No | Sí |
| A través de RD Gateway o Connection Broker | Sí | No | — |

- **Administración propia de servidores**: Remote Credential Guard (`mstsc /remoteGuard`).
- **Soporte a equipos de usuario que pueden estar comprometidos**: Restricted Admin (`mstsc /restrictedAdmin`) o una cuenta de LAPS. Microsoft desaconseja ahí Remote Credential Guard, porque el canal abierto permite actuar como el técnico.
- Destino: *Remote host allows delegation of nonexportable credentials*, que equivale a `DisableRestrictedAdmin=0`. Cliente: *Restrict delegation of credentials to remote servers*.
- Restricted Admin acepta autenticarse con un hash: es una puerta más si el grupo de administradores no está limpio.

## Otros ajustes

| Ajuste | Recomendado | Efecto secundario |
|--------|-------------|-------------------|
| WDigest `UseLogonCredential` | 0 o ausente | Ninguno en sistemas actuales. Un 1 nuevo es indicio de ataque |
| `CachedLogonsCount` | 0 o 1 en servidores; 1 a 4 en portátiles (Windows trae 10) | Con 0 nadie entra sin ver un DC |
| *Denegar el acceso desde la red* a cuentas locales (`S-1-5-113` y `S-1-5-114`) | Sí, con LAPS | Clústeres y herramientas que usan cuentas locales |
| `LocalAccountTokenFilterPolicy` | 0 o ausente | Administración remota con cuentas locales |
| `LmCompatibilityLevel` | 5 | Equipos antiguos con NTLMv1 |
| *La cuenta es confidencial y no se puede delegar* | En toda cuenta con privilegios | Aplicaciones que deleguen como administrador |

## Firma SMB

| Sistema | Exige al conectarse (cliente) | Exige a quien se conecta (servidor) |
|---------|:---:|:---:|
| Windows 11 24H2 Pro, Enterprise y Education | Sí | Sí |
| Windows Server 2025 | Sí | No |
| Windows 11 24H2 Home | No | No |

Comprobar: `Get-SmbClientConfiguration` y `Get-SmbServerConfiguration`, propiedad `RequireSecuritySignature`. GPO: Opciones de seguridad > *Microsoft network client / server: Digitally sign communications (always)*. Exigirla **impide el acceso de invitado** y afecta a NAS e impresoras antiguas. Usa nombre y no IP, para que haya Kerberos. Para alias, `netdom computername` en lugar de un CNAME.

## Cerrar la retransmisión de NTLM

1. Firma SMB exigida en DC y servidores.
2. Firma y channel binding de LDAP: [seguridad-tier0](seguridad-tier0.md).
3. AD CS: quitar la inscripción web o exigir HTTPS con EPA (ESC8) y cifrado RPC (ESC11): [adcs-adfs-adlds](adcs-adfs-adlds.md).
4. Cola de impresión deshabilitada en DC; WebClient detenido en servidores.
5. LLMNR y NetBIOS sobre TCP/IP deshabilitados.
6. `ms-DS-MachineAccountQuota` a 0.
7. Reducir NTLM hasta retirarlo: [kerberos-cuentas-servicio](kerberos-cuentas-servicio.md).

## Protected Users, directivas y silos

**Protected Users** (nivel funcional 2012 R2): sin NTLM, sin DES ni RC4 en la preautenticación, sin delegación, TGT de 4 horas no renovable y sin inicio de sesión en caché.

- Nunca cuentas de servicio ni de equipo.
- Nunca todas las cuentas de Domain o Enterprise Admins de golpe: no hay forma de esquivar las restricciones. Deja fuera la de emergencia.
- La cuenta necesita clave AES: cambia antes la contraseña si es muy antigua.

**Directivas de autenticación**: limitan la vida del TGT y **desde qué equipos** puede iniciar sesión una cuenta. **Silos**: agrupan usuarios, equipos y servicios bajo directivas; cada cuenta pertenece a uno solo.

1. Habilita en los DC la compatibilidad del KDC con notificaciones (*Always provide claims*) y en los clientes el blindaje de Kerberos.
2. Crea la directiva y el silo en **modo auditoría**.
3. Habilita los registros de `Applications and Services Logs\Microsoft\Windows\Authentication`: vienen deshabilitados.
4. Añade una cuenta de Tier 0 y su PAW; revisa los fallos durante al menos dos semanas.
5. Exige. La cuenta integrada con RID 500 queda siempre exenta.

```powershell
Get-ADAuthenticationPolicySilo -Filter * | Select-Object Name, Enforce
Get-ADAuthenticationPolicy -Filter * | Select-Object Name, Enforce, UserTGTLifetimeMins
```

## Orden sugerido

LAPS → WDigest y caché → LSA en auditoría → firma SMB y LDAP → Credential Guard → Protected Users por fases → RDP → silos en Tier 0.

## Fuentes

- [Credential Guard](https://learn.microsoft.com/windows/security/identity-protection/credential-guard/)
- [LSA protegida](https://learn.microsoft.com/windows-server/security/credentials-protection-and-management/configuring-additional-lsa-protection)
- [Remote Credential Guard](https://learn.microsoft.com/windows/security/identity-protection/remote-credential-guard)
- [Cuentas protegidas, directivas y silos](https://learn.microsoft.com/windows-server/identity/ad-ds/manage/how-to-configure-protected-accounts)
- [Firma SMB](https://learn.microsoft.com/windows-server/storage/file-server/smb-signing)
