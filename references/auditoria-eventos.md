# Auditoría y eventos

## Recorrido de una auditoría de solo lectura

1. **Alcance**: bosques, dominios, autorización por escrito, cuenta con lectura.
2. **Estado**: `Get-ADResumenDominio.ps1` y `Test-ADSalud.ps1`.
3. **Privilegios**: `Get-ADGruposPrivilegiados.ps1`, `Get-ADPermisosDCSync.ps1`, ACL de AdminSDHolder y de la OU de DC.
4. **Cuentas y objetos**: `Get-ADCuentasRiesgo.ps1`, `Get-ADObjetosAnomalos.ps1`, `Get-ADPersistencia.ps1`.
5. **Configuración y protocolos**: `Get-ADConfiguracionDominio.ps1`, `Get-ADKerberosRC4.ps1`, eventos LDAP 2887 y 2889, NTLM.
6. **GPO y scripts**: `Export-GPOAuditoria.ps1`, `Get-ADScriptsInicioSesion.ps1`.
7. **AD CS e híbrido**: `Get-ADCSPlantillasRiesgo.ps1` y la lista de [hibrido-entra.md](hibrido-entra.md).
8. **Detección**: política efectiva y retención de registros.
9. **Recuperación**: última copia y última prueba de restauración.

Lista completa de controles con su criterio: [controles-auditoria.md](controles-auditoria.md). Herramientas externas para ampliar: [herramientas-comunidad.md](herramientas-comunidad.md).

Por hallazgo: objeto (DN o SID), evidencia (consulta y fecha), riesgo, propietario, corrección, reversión y prioridad. Pregunta útil para cada miembro de un grupo privilegiado: por qué está ahí y si puede hacer su trabajo de otra forma.

Limitaciones que hay que declarar: una consulta es una foto del momento, `lastLogonTimestamp` tiene retraso, y sin retención de registros no se puede afirmar que algo no ocurrió.

## Política de auditoría avanzada en DC

Activa "Forzar la configuración de subcategorías" y comprueba con `auditpol`, que muestra lo efectivo (una GPO no siempre lo refleja). Los GUID evitan el problema del idioma:

| Subcategoría | GUID | Configuración |
|--------------|------|---------------|
| Credential Validation | {0CCE923F-69AE-11D9-BED3-505054503030} | Correcto y error |
| Kerberos Authentication Service | {0CCE9242-69AE-11D9-BED3-505054503030} | Correcto y error |
| Kerberos Service Ticket Operations | {0CCE9240-69AE-11D9-BED3-505054503030} | Correcto y error |
| User Account Management | {0CCE9235-69AE-11D9-BED3-505054503030} | Correcto y error |
| Computer Account Management | {0CCE9236-69AE-11D9-BED3-505054503030} | Correcto y error |
| Security Group Management | {0CCE9237-69AE-11D9-BED3-505054503030} | Correcto y error |
| Directory Service Access | {0CCE923B-69AE-11D9-BED3-505054503030} | Correcto y error |
| Directory Service Changes | {0CCE923C-69AE-11D9-BED3-505054503030} | Correcto |

```powershell
auditpol /get /subcategory:"{0CCE923C-69AE-11D9-BED3-505054503030}"
```

4662 y 5136 solo aparecen si el objeto tiene además una SACL que los genere.

## Eventos que vigilar

| Evento | Qué indica | Prioridad |
|--------|------------|-----------|
| 1102 | Registro de seguridad borrado | Alta |
| 4719 | Cambio en la política de auditoría | Alta |
| 4765, 4766 | sIDHistory agregado o intentado | Alta |
| 4794 | Intento de cambiar la contraseña DSRM | Alta |
| 4964 | Inicio de sesión de grupo especial configurado | Alta |
| 4728, 4732, 4756 | Alta en grupo de seguridad (global, local, universal) | Alta si el grupo es privilegiado |
| 4662 con GUID de replicación desde un origen que no es DC | Posible DCSync | Alta |
| 5136, 5137 en AdminSDHolder, raíz, OU de DC o GPO | Cambio de permisos o GPO | Alta |
| 4706, 4716, 4865 a 4867 | Confianza creada o modificada | Alta |
| 4739, 4713 | Directiva de dominio o Kerberos modificada | Media |
| 4720, 4722, 4724, 4738 | Ciclo de vida de cuentas | Según la cuenta |
| 4780 | ACL reescrita por SDProp | Media |
| 4769 con cifrado 0x17 | Ticket RC4: heredado o Kerberoasting | Media; alta si es en ráfaga |
| 4768 con preautenticación 0 | Cuenta sin preautenticación | Media |
| 4771, 4776, 4625 en volumen | Difusión de contraseñas | Por umbral |
| 4740 | Bloqueo de cuenta | Operativo |
| 4882, 4885, 4887, 4890 | AD CS | Según contexto |

Microsoft clasifica como "Low" varios eventos aislados (por ejemplo, 4728): la prioridad de esta tabla depende del objeto afectado.

GUID de replicación en 4662: `1131f6aa-9c07-11d1-f79f-00c04fc2dcd2` (Get-Changes), `1131f6ad-9c07-11d1-f79f-00c04fc2dcd2` (Get-Changes-All). La cuenta de Entra Connect con PHS los genera de forma legítima.

Indicios de compromiso, señuelos y consultas: [respuesta-incidentes.md](respuesta-incidentes.md).

Retención: enviar a SIEM, o al menos 90 días en línea con objetivo de un año.

## Que los registros existan y duren

Activar la auditoría no sirve si el registro se sobrescribe en horas o si el canal está apagado.

| Registro | Ajuste | Por qué |
|----------|--------|---------|
| Security en DC | 2 GB o más, según volumen medido | El tamaño por defecto es de decenas de MB |
| System, Application | 256 MB | |
| PowerShell/Operational | 128 MB, con registro de bloques de script y de módulos | Los guiones quedan visibles aunque estén ofuscados. Puede capturar secretos: restringe quién lo lee |
| `Microsoft-Windows-Authentication/*` (tres canales) | Habilitar: vienen apagados | Protected Users y directivas de autenticación |
| CAPI2/Operational | Habilitar en CA y mientras se diagnostica | Certificados |
| Creación de procesos (4688) con línea de comandos | Solo tras valorar el volumen | Base de muchas reglas de detección. La línea de comandos puede llevar contraseñas |

Los tamaños son una propuesta de la comunidad: mide cuántas horas cubre el registro y ajusta. Comprobación:

```powershell
Get-WinEvent -ListLog Security, System, 'Microsoft-Windows-PowerShell/Operational', 'Microsoft-Windows-Authentication/*' |
  Select-Object LogName, IsEnabled, @{n='MB';e={[int]($_.MaximumSizeInBytes/1MB)}}, LogMode, RecordCount
(Get-WinEvent -LogName Security -Oldest -MaxEvents 1).TimeCreated     # hasta cuándo llega de verdad
```

**Centralizar sin agente**: Windows Event Forwarding envía a un recolector con Kerberos. El recolector guarda evidencia de los DC: trátalo como Tier 0 y no lo instales en un DC. Vigila los orígenes que dejan de enviar.

**Con Defender for Identity**, el módulo oficial comprueba auditoría, SACL y GPO que el sensor necesita:

```powershell
Install-Module DefenderForIdentity -Scope CurrentUser
Test-MDIConfiguration -Mode Domain -Configuration All
Get-MDIConfiguration -Mode Domain -Configuration All | Where-Object { -not $_.Status }
New-MDIConfigurationReport -Path C:\Evaluacion\MDI -Mode Domain
```

`Test-`, `Get-` y el informe solo leen. `Set-MDIConfiguration` **crea y vincula GPO** y cambia SACL: con control de cambios, primero `-WhatIf`, y `-SkipGpoLink` para vincular a mano. Si las GPO se llaman distinto, indica `-GpoNamePrefix` o saldrán como inexistentes.

Sin él, `audit-settings` de WELA dice qué reglas Sigma quedan sin datos: [herramientas-comunidad.md](herramientas-comunidad.md).

## Reglas de detección ya escritas

No empieces de cero. Elige pocas, pruébalas y asígnales dueño.

| Fuente | Qué aporta |
|--------|------------|
| [Azure-Sentinel](https://github.com/Azure/Azure-Sentinel), carpetas `Solutions/Microsoft Entra ID` y `Solutions/Windows Security Events` | Reglas KQL de Microsoft |
| [Sigma](https://github.com/SigmaHQ/sigma), `rules/windows/builtin/security` | Reglas neutras que se convierten a cada SIEM. Licencia DRL 1.1: conserva la autoría |
| [Attack and Defense Playbook](https://github.com/Cloud-Architekt/AzureAD-Attack-Defense) | Escenarios de Entra con detección y mitigación |

Primeras candidatas en Entra: rol privilegiado asignado fuera de PIM, credencial nueva en una aplicación, consentimiento de permisos de roles, exclusión nueva o directiva de acceso condicional deshabilitada, federación de dominio modificada, métodos de autenticación cambiados en cuentas privilegiadas, acceso entre tenants modificado, difusión de contraseñas contra Seamless SSO.

En AD: replicación desde un origen que no es DC, registro de seguridad borrado, `sIDHistory`, y lo que [respuesta-incidentes.md](respuesta-incidentes.md) marca como indicio.

## Fuentes

- https://learn.microsoft.com/windows-server/identity/ad-ds/plan/appendix-l--events-to-monitor
- https://learn.microsoft.com/windows-server/identity/ad-ds/plan/security-best-practices/audit-policy-recommendations
- https://learn.microsoft.com/defender-for-identity/deploy/configure-windows-event-collection
- https://learn.microsoft.com/powershell/module/defenderforidentity/
