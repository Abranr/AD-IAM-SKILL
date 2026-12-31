# Identidad híbrida: AD DS y Microsoft Entra ID

Roles, PIM, acceso condicional y gobierno en la nube: [entra-id.md](entra-id.md).

## Elegir motor de sincronización

| Capacidad | Connect Sync | Cloud Sync |
|-----------|--------------|-----------|
| Usuarios, grupos, contactos, hash de contraseñas, escritura diferida de contraseñas | Sí | Sí |
| Dispositivos (unión híbrida) | Sí | Sí, se habilita aparte |
| Bosques desconectados | No | Sí |
| Varios agentes activos | No (servidor en staging) | Sí |
| Reglas avanzadas | Sí | No, generador de expresiones |
| Aprovisionar grupos hacia AD | No | Sí |
| Límites | Grupos de hasta 250 000 miembros | 150 000 objetos por dominio, grupos de 50 000 |

Microsoft desarrolla las funciones nuevas en Cloud Sync. Los límites cambian: confirma en `microsoft_docs_fetch(url="https://learn.microsoft.com/entra/identity/hybrid/cloud-sync/connect-to-cloud-sync-decision-guide")`.

## Fecha límite

Connect Sync debe estar en **2.6.84.0 o posterior con autenticación basada en aplicación antes del 7 de abril de 2027**; después deja de sincronizar. El instalador solo se descarga del centro de administración de Entra. Confirma en `microsoft_docs_fetch(url="https://learn.microsoft.com/entra/identity/hybrid/connect/how-to-connect-install-prerequisites")`.

```powershell
# En el servidor de Connect Sync
Import-Module ADSync
Get-ADSyncScheduler
Get-ADSyncConnectorRunStatus                # vacío = motor inactivo, no es un error
(Get-ADSyncGlobalSettings).Parameters | Where-Object Name -eq 'Microsoft.Synchronize.ServerConfigurationVersion'
Start-ADSyncSyncCycle -PolicyType Delta     # Initial = completa (cambio)
```

## Método de autenticación

| Método | Nota |
|--------|------|
| PHS | Preferido. Actívalo aunque haya federación o PTA: detecta credenciales filtradas y sirve de respaldo |
| PTA | Valida contra AD local; mínimo tres agentes; los servidores son Tier 0 |
| Federación (AD FS) | A migrar |

## Lista de seguridad híbrida

- [ ] Servidor de sincronización en Tier 0, incluido el de staging, sin NTLM saliente innecesario.
- [ ] Cuenta conectora (`MSOL_*` o personalizada) fuera de Domain Admins y Enterprise Admins. Con PHS necesita permisos de replicación; sin PHS, retirarlos.
- [ ] Contraseña de la cuenta conectora cambiada en los últimos 90 días.
- [ ] `AZUREADSSOACC$` (Seamless SSO) rotada en los últimos **30 días**, sin RC4 y sin delegación, o Seamless SSO retirado si ya no se usa. Quien controla la cuenta puede suplantar a usuarios sincronizados. Detalle más abajo.
- [ ] Cuentas privilegiadas de Entra **solo en la nube**; ninguna cuenta con privilegios en ambos lados.
- [ ] Cuentas de Tier 0 locales fuera del ámbito de sincronización.
- [ ] Coincidencia flexible (soft match) y toma por coincidencia estricta (hard match takeover) bloqueadas si no se necesitan.
- [ ] MFA resistente a suplantación para roles privilegiados y PIM para acceso puntual.
- [ ] Alerta por inicio de sesión de la cuenta de sincronización fuera de su servidor.

```powershell
Get-ADComputer -Filter 'Name -eq "AZUREADSSOACC"' -Properties PasswordLastSet | Select-Object Name, PasswordLastSet
Get-ADUser -LDAPFilter '(sAMAccountName=MSOL_*)' -Properties PasswordLastSet, memberOf
# Bloqueos de coincidencia (Microsoft Graph PowerShell, lectura)
Connect-MgGraph -Scopes 'OnPremDirectorySynchronization.Read.All'
(Get-MgDirectoryOnPremiseSynchronization).Features | Select-Object BlockSoftMatchEnabled, BlockCloudObjectTakeoverThroughHardMatchEnabled
```

## Connect Sync con identidad de aplicación

Sustituye a la cuenta `Sync_*` con contraseña por una aplicación con certificado. Manual desde 2.5.3.0 y automática desde 2.5.76.0; obligatoria en la fecha límite de arriba.

```powershell
Get-ADSyncEntraConnectorCredential    # ConnectorIdentityType: Application o ServiceAccount
Get-Tpm | Select-Object TpmPresent, TpmReady
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1011, 1012, 1014 } -MaxEvents 20 -ErrorAction SilentlyContinue
```

- El certificado gestionado dura **90 días** y se renueva solo si el planificador funciona. 1011 avisa al consumirse el 70 %, 1012 indica que caducó y 1014 que se usa una aplicación o certificado propios sin TPM. Un planificador suspendido durante semanas acaba en sincronización detenida.
- Con TPM 2.0 la clave no sale del equipo. Sin él queda en software, al alcance de un administrador local: razón de más para que el servidor sea Tier 0.
- **Quien puede agregar credenciales a esa aplicación controla la sincronización**: sin propietarios asignados, y Application Administrator, Cloud Application Administrator y `Application.ReadWrite.All` tratados como nivel 0. Agrega el bloqueo de propiedades de instancia.
- Con licencia Workload Identities Premium: acceso condicional que solo admita la IP de salida del servidor.
- Alerta ante cualquier credencial nueva fuera de la renovación prevista.
- Después de migrar, retira la cuenta antigua (`Remove-ADSyncAADServiceAccount`) y sus exclusiones de acceso condicional. Al dar de baja un servidor, elimina también su aplicación.

Vuelta atrás: `Set-ADSyncScheduler -SyncCycleEnabled $false`, `Add-ADSyncAADServiceAccount`, comprobar `ServiceAccount` y reactivar. Tarda hasta 15 minutos en ser efectiva.

## Seamless SSO

Primero pregunta si hace falta: los equipos unidos a Entra o híbridos ya obtienen SSO con el PRT. Si se conserva:

| Control | Valor | Nota |
|---------|-------|------|
| Rotación de la clave | Cada 30 días como máximo | No es automática. Defender for Identity solo avisa a los 90, así que su silencio no prueba que se cumpla |
| Cifrado de la cuenta | AES (`0x18` o AES256) | Si tenía RC4, **rota la clave antes** de cambiar el tipo o Seamless SSO deja de funcionar |
| Delegación | Ninguna, ni desde ni hacia la cuenta | Objeto en una OU de Tier 0 |
| Channel binding | `kerberosChannelBinding = enabled` | Contra retransmisión. Directiva de Graph `beta` |

Rotar (cambio), en el servidor de Connect Sync que no está en staging:

```powershell
Set-Location "$env:ProgramFiles\Microsoft Azure Active Directory Connect"
Import-Module ADSync
Import-Module .\AzureADSSO.psd1
New-AzureADSSOAuthenticationContext          # Hybrid Identity Administrator
Get-AzureADSSOStatus | ConvertFrom-Json      # bosques habilitados
Update-AzureADSSOForest -OnPremCredentials (Get-Credential)   # CONTOSO\admin
```

- **Una sola vez por bosque**: repetirlo seguido corta el SSO hasta que caduquen los tickets.
- La cuenta de Domain Admin usada no puede estar en Protected Users: la operación falla. Con permisos delegados, agrega `-PreserveCustomPermissionsOnDesktopSsoAccount`.

Channel binding: `GET https://graph.microsoft.com/beta/policies/authenticationFeatureTogglePolicy` (permiso `Policy.Read.AuthFeatureToggle`). `notConfigured` no equivale a `disabled`: aplica el valor del servicio. Antes de activarlo, guarda el valor actual y busca proxies que inspeccionen TLS. Firefox no lo admite y pasa a pedir inicio de sesión en la nube. Que el usuario entre no demuestra que usó Seamless SSO: compruébalo en el registro (`authenticationProtocol = seamlessSso`).

## Incidente de Entra Connect Health (2026)

Un fallo del servicio, activo del 2026-07-23 al 2026-11-19, permitió leer datos de tenants: correos de los contactos técnicos (en algunos, de administradores), nombre e ID del tenant, licencia y estado de sincronización. Según Microsoft, **no** salieron contraseñas, hashes, tokens ni topología, y no detectó cambios de configuración. No hay nada que actualizar. El riesgo es la suplantación dirigida a tus administradores.

1. Comprueba si te afecta en Azure Portal, Service Health, Security advisories. **No** uses enlaces de un correo.
2. Avisa a SOC, mesa de ayuda y contactos técnicos: esperen correos, llamadas y mensajes de Teams muy creíbles.
3. Revisa los contactos: `Get-EntraConfiguracionTenant.ps1`. Buzón compartido en lugar de un administrador.
4. Si un contacto es administrador: método resistente a la suplantación y PIM (`Get-EntraMfaRegistro.ps1`).
5. Revisa cambios de información de seguridad y altas de roles desde el 2026-07-23, hasta donde alcance tu retención.
6. En Connect Health, sustituye "notificar a todos los administradores globales" por un buzón de operaciones.

Datos de Help Net Security (2026-11-23) y LazyAdmin; contrástalos con el aviso de tu tenant.

## Problemas frecuentes

| Síntoma | Revisar |
|---------|---------|
| Atributo duplicado | `proxyAddresses` y UPN repetidos; IdFix antes de sincronizar |
| `InvalidHardMatch` o "Hard match operation blocked" | Desde el 2026-07-01 se bloquea si la cuenta de nube tiene un rol privilegiado, activo o elegible, o ya tiene `onPremisesObjectIdentifier`. **No lo fuerces**: confirma antes que es la misma persona, puede ser un intento de toma de cuenta |
| El usuario no aparece | Filtro de OU, regla de ámbito, `isCriticalSystemObject`, ejecución del planificador |
| Grupos privilegiados no se sincronizan | Los objetos críticos del sistema se excluyen: comportamiento esperado |
| Contraseña no actualizada | PHS habilitado, permisos de replicación, eventos 656 y 657 en el servidor |
| Borrado masivo detenido | Protección contra eliminación accidental (umbral 500): investiga antes de desactivarla |

Para resolver un hard match legítimo: retira el rol o la elegibilidad el tiempo justo, sincroniza y devuélvelo; si el bloqueo es por `onPremisesObjectIdentifier`, ponlo a `null` con Graph `beta` (permiso `User-OnPremisesSyncBehavior.ReadWrite.All`). La opción `allowOnPremUpdateOfOnPremisesObjectIdentifierEnabled` quita la protección a **todo** el tenant: solo como último recurso y con fecha de cierre. Detalle: https://learn.microsoft.com/entra/identity/hybrid/connect/tshoot-connect-sync-errors

## Entra Domain Services no es AD DS local

Es un dominio administrado: sin Domain Admins ni Enterprise Admins, sin extensión de esquema, con RC4 deshabilitado permanentemente desde julio de 2026. No sustituye a los DC locales ni los extiende.

## Fuentes

- https://learn.microsoft.com/entra/identity/hybrid/connect/how-to-connect-sso-faq
- https://learn.microsoft.com/entra/identity/authentication/kerberos-channel-binding
- https://learn.microsoft.com/entra/identity/hybrid/connect/authenticate-application-id
- https://github.com/Cloud-Architekt/AzureAD-Attack-Defense
- https://learn.microsoft.com/defender-for-identity/security-posture-assessments/hybrid-security
- https://learn.microsoft.com/entra/identity/hybrid/cloud-sync/what-is-cloud-sync
