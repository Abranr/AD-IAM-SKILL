# Lista de controles de auditoría

Qué comprobar, con qué y cuándo es un hallazgo. Redactada a partir de las comprobaciones que comparten PingCastle, Testimo, Locksmith, Maester, SCuBA (CISA) y Zero Trust Assessment, contrastadas con Microsoft cuando se indica. Los umbrales son criterios de revisión: prevalece la política de la organización.

Uso: ejecuta el script, marca cada fila como cumple, no cumple, no aplica o **no evaluado**, y pasa los incumplimientos a `assets/registro-hallazgos.csv`. No evaluado nunca equivale a cumple.

## Bosque y dominio

| Control | Hallazgo si | Cómo |
|---------|-------------|------|
| `dSHeuristics` | Valores de la tabla siguiente | `Get-ADConfiguracionDominio` |
| Pre-Windows 2000 Compatible Access | Contiene Everyone, Anonymous o Authenticated Users | `Get-ADConfiguracionDominio` |
| `ms-DS-MachineAccountQuota` | Mayor que 0 | `Get-ADConfiguracionDominio` |
| krbtgt | Más de 180 días | `Get-ADConfiguracionDominio` |
| `AZUREADSSOACC$` | Clave con más de 30 días, RC4 o alguna delegación | `Get-ADConfiguracionDominio` |
| Copia de seguridad | Sin firma reciente en cada partición | `Get-ADConfiguracionDominio`, `repadmin /showbackup` |
| Papelera de reciclaje | Deshabilitada | `Get-ADConfiguracionDominio` |
| Confianzas | Externa sin cuarentena, delegación de TGT, sin AES | `Get-ADConfiguracionDominio` |
| Objetos en conflicto, SID huérfanos | Existen | `Get-ADObjetosAnomalos` |
| UPN igual al nombre de otra cuenta | Existe | `Get-ADObjetosAnomalos` |
| Subredes sin sitio | Clientes sin subred declarada en `netlogon.log` (`NO_CLIENT_SITE`) | Registro de cada DC |
| Transferencia y actualización de zonas DNS | Transferencia a cualquiera, actualización no segura | `Get-DnsServerZone` |

### dSHeuristics

Atributo de todo el bosque en `CN=Directory Service,CN=Windows NT,CN=Services` de la partición Configuración. Vacío es lo normal. Las posiciones cuentan desde 1.

| Posición | Peligroso | Efecto |
|----------|-----------|--------|
| 7 | 2 | Operaciones LDAP anónimas |
| 8 | Distinto de 0 | NSPI anónimo |
| 16 | Distinto de 0 | Excluye de AdminSDHolder: 1 Account, 2 Server, 4 Print y 8 Backup Operators, sumados en hexadecimal |
| 21 | Distinto de 0 | No comprueba unicidad de UPN o SPN |
| 28 y 29 | 2 | Desactiva la mitigación de CVE-2021-42291. 0 audita, 1 la exige |
| 31 | Distinto de 0 | Server 2025: atributos confidenciales sin sesión cifrada |

Al modificarlo conserva los demás caracteres. Las posiciones 10, 20 y 30 deben valer 1, 2 y 3.

## Controladores de dominio

| Control | Hallazgo si |
|---------|-------------|
| Print Spooler y WebClient | En ejecución en un DC |
| SMB | SMBv1 habilitado o firma no exigida |
| LDAP | Sin firma exigida o sin channel binding |
| TLS en LDAPS | Acepta TLS 1.0 o 1.1 |
| Propietario del objeto DC | Distinto de Domain Admins, Administrators o Enterprise Admins |
| Contraseña del DC | Más de 45 días sin cambiar |
| Inicio de sesión local y por RDP | Derecho concedido a grupos amplios u operadores |
| Tareas, servicios y agentes | Cuentas que no son de Tier 0 con control del DC |
| RODC | Cuentas privilegiadas en caché, o escritura en SYSVOL |
| Registro | PowerShell sin registro de bloques, política avanzada incompleta |

## Cuentas y privilegios

| Control | Hallazgo si | Cómo |
|---------|-------------|------|
| Administradores | Más de los justificados, inactivos, con correo, con SPN o delegables | `Get-ADGruposPrivilegiados`, `Get-ADCuentasRiesgo` |
| Contraseña de administrador | `pwdLastSet` reciente sin cambio real | `Get-ADObjetosAnomalos -RevisarCambioFalso` |
| DnsAdmins, operadores | Tienen miembros | `Get-ADConfiguracionDominio`, `Get-ADGruposPrivilegiados` |
| Delegación | Sin restricciones fuera de DC, o hacia un DC | `Get-ADCuentasRiesgo` |
| ACL en raíz, OU y AdminSDHolder | Escritura a grupos amplios o a Tier 1 | `Get-ADDelegaciones`, `Get-ADPermisosDCSync` |
| gMSA | Lectura de contraseña a grupos amplios | `PrincipalsAllowedToRetrieveManagedPassword` |
| Exchange heredado | Grupos de Exchange con control de la raíz | `Get-ADPermisosDCSync` |
| Credenciales de clave | En un administrador que no usa Windows Hello, o en un DC sin motivo | `Get-ADPersistencia` |
| Mapeo de certificados | `altSecurityIdentities` débil o en cuentas privilegiadas | `Get-ADPersistencia` |
| Grupo principal | Es un grupo privilegiado: no figura en `memberOf` | `Get-ADPersistencia` |
| SPN sin servidor | Todos los servidores de sus SPN han desaparecido | `Get-ADSpnUsuarios` |
| Entidades sombra | Existen fuera de un bosque de administración | `Get-ADPersistencia` |
| Atributos de LAPS y BitLocker | Sin el bit confidencial en `searchFlags` | `Get-ADPersistencia` |
| DNS | Registro `*`, `wpad` o `isatap` sin justificar; lista de bloqueo desactivada | `Get-ADPersistencia`, `Get-DnsServerGlobalQueryBlockList` |

## GPO, SYSVOL y scripts

| Control | Hallazgo si | Cómo |
|---------|-------------|------|
| Contraseñas en GPP | `cpassword` en SYSVOL | `Export-GPOAuditoria` |
| Scripts de inicio | Editables por grupos amplios, con credenciales, o en servidores inexistentes | `Get-ADScriptsInicioSesion` |
| Edición de GPO | Permiso a quien no es Tier 0 en una GPO que llega a Tier 0 | `Export-GPOAuditoria` |
| Archivos desplegados | Origen en una carpeta editable o en otro dominio | Informe de GPO |
| LLMNR y NetBIOS | Sin deshabilitar | Informe de GPO |
| WSUS | URL por HTTP | Informe de GPO |

## AD CS

Tabla ESC completa en [adcs-adfs-adlds.md](adcs-adfs-adlds.md). Script: `Get-ADCSPlantillasRiesgo`, y con `-ObjetosPKI` para ESC5.

## Entra ID

| Control | Referencia SCuBA | Cómo |
|---------|------------------|------|
| Autenticación heredada bloqueada | 1.1 | `Test-EntraCoberturaCA` |
| Riesgo alto de usuario e inicio de sesión | 2.x | `Test-EntraCoberturaCA` |
| MFA para todos, resistente para roles privilegiados | 3.1, 3.2, 3.6 | `Test-EntraCoberturaCA`, `Get-EntraMfaRegistro` |
| SMS, voz y correo deshabilitados | 3.5 | `Get-EntraConfiguracionTenant` |
| Flujo de código de dispositivo bloqueado | 3.9 | `Test-EntraCoberturaCA` |
| Registros enviados al SIEM | 4.1 | Configuración de diagnóstico |
| Registro de aplicaciones y consentimiento restringidos | 5.1 a 5.3 | `Get-EntraConfiguracionTenant` |
| Secretos y certificados con límite | 5.5 a 5.7 | `Get-EntraConfiguracionTenant`, `Get-EntraAplicacionesRiesgo` |
| De 2 a 8 administradores globales, y no más que el resto de roles muy privilegiados | 7.1, 7.2 | `Get-EntraRolesPrivilegiados` |
| Cuentas privilegiadas solo en la nube | 7.3 | `Get-EntraRolesPrivilegiados` |
| Sin asignación activa permanente; aprobación y alerta para administrador global | 7.4 a 7.9 | PIM |
| Invitados restringidos | 8.x | `Get-EntraConfiguracionTenant` |
| Agentes de riesgo bloqueados | 9.1 | Acceso condicional para agentes |

Otros que aparecen en Zero Trust Assessment y se olvidan: acciones protegidas para cambiar acceso condicional, grupos de exclusión en una unidad administrativa de administración restringida, URI de redirección con dominios abandonados, aplicaciones con permisos altos sin propietario, y administradores globales sin acceso permanente a suscripciones de Azure.

Diferencias entre fuentes: CISA admite hasta ocho administradores globales y Microsoft recomienda menos de cinco. Para la vigencia de certificados de aplicación, CISA propone 365 días y Microsoft 180. Documenta cuál adopta la organización.

## Credenciales federadas y plataformas de código

| Control | Hallazgo si | Cómo |
|---------|-------------|------|
| Sujeto de la credencial federada | Usa el nombre del repositorio o confía en `pull_request` | `Get-EntraCredencialesFederadas` |
| Credencial huérfana | El repositorio o proyecto ya no existe | `Get-EntraCredencialesFederadas` |
| Pipeline con permisos de Tier 0 | Se ejecuta sin aprobación de otra persona | Revisión del entorno en la plataforma |
| Baja en la plataforma de código | Tokens o claves SSH vivos de una cuenta deshabilitada | [plataformas-codigo.md](plataformas-codigo.md) |

## Equipos, Azure y externos

| Control | Hallazgo si | Cómo |
|---------|-------------|------|
| LSA protegida y Credential Guard | Sin evento Wininit 12, o sin ejecutarse en servidores miembro compatibles | `Test-ADProteccionCredenciales` |
| WDigest | `UseLogonCredential` = 1 | `Test-ADProteccionCredenciales` |
| Firma SMB en DC y servidores | No exigida | `Test-ADProteccionCredenciales` |
| Cola de impresión en DC | En ejecución o en automático | `Test-ADProteccionCredenciales`, `Test-ADSalud` |
| Acceso remoto fuera de los grupos | Una cuenta normal en Remoting, WMI o Registro de un DC | `Get-ADDescriptoresRemotos` |
| Acceso elevado en Azure | Alguien con rol en `/` | `Get-AzureRbacPrivilegios` |
| Propietarios de suscripción | Más de 3, invitados o aplicaciones | `Get-AzureRbacPrivilegios` |
| Invitados | Más de 90 días sin uso, o sin patrocinador | `Get-EntraInvitados` |
| Registros de Entra | Sin exportar fuera del tenant | [supervision-riesgo.md](supervision-riesgo.md) |

## Fuentes

- https://learn.microsoft.com/openspecs/windows_protocols/ms-adts/e5899be4-862e-496f-9a38-33950617d2c5
- https://support.microsoft.com/topic/kb5008383-active-directory-permissions-updates-cve-2021-42291-536d5555-ffba-4248-a60e-d6cbc849cde1
- https://learn.microsoft.com/entra/identity/enterprise-apps/tutorial-enforce-secret-standards
- https://github.com/cisagov/ScubaGear/blob/main/PowerShell/ScubaGear/baselines/aad.md
