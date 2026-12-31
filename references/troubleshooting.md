# Resolución de problemas

Orden que ahorra tiempo: **DNS, hora, red y puertos, replicación, SYSVOL, y solo después la aplicación.**

## Replicación

```powershell
repadmin /replsummary
repadmin /showrepl DC01 /verbose
repadmin /queue DC01
Get-ADReplicationFailure -Target contoso.com -Scope Domain
repadmin /syncall DC01 /AdeP        # fuerza la salida desde DC01 a todo el bosque (cambio operativo)
repadmin /showobjmeta DC01 "<DN>"   # quién cambió qué atributo, en qué DC y cuándo
```

| Error | Significado | Primer paso |
|-------|-------------|-------------|
| 5 | Acceso denegado | Hora, canal seguro del DC, SPN |
| 1722 | RPC no disponible | Puerto 135 y dinámicos, DNS |
| 1256 | Sistema remoto no disponible | Conectividad; suele acompañar a otro error, resuelve ese primero |
| 1753 | Sin extremos en el asignador RPC | Servicio detenido, puertos dinámicos o DNS que apunta a otro servidor |
| 1908 | No encuentra un KDC | Servicio KDC, DNS y Kerberos |
| 1396 | Nombre de cuenta de destino incorrecto | SPN ausente o en la cuenta de otro equipo |
| 8453 | Acceso a replicación denegado | Permisos de replicación o ejecución sin elevar |
| 8524, eventos 2087 y 2088 | Fallo de búsqueda DNS | CNAME en `_msdcs` |
| 8606, eventos 1388 y 1988 | Objetos persistentes | `repadmin /removelingeringobjects ... /advisory_mode` |
| 8614, evento 2042 | Supera la vigencia de desecho | No forzar la replicación. Descarta antes un salto de hora. Degradar a la fuerza es lo más rápido, pero pierde los cambios que ese DC no replicó: si los tuvo, sigue el plan de recuperación de Learn |
| -2146893022 | Nombre de entidad de seguridad incorrecto | Primero DNS: un nombre que resuelve a otro DC da este error. Después, contraseña del DC desincronizada: KDC y `netdom resetpwd` |
| 8461, 8477 | Desplazada por otra tarea, o en curso | Informativos. Si persisten con eventos 2094 o 1839, revisa `repadmin /queue` y el disco |

Evento 2095 (reversión de USN): el DC se restauró desde una instantánea no admitida. Aíslalo, degrádalo por la fuerza y vuelve a promoverlo.

## Bloqueos de cuenta

```powershell
$pdc = (Get-ADDomain).PDCEmulator
Get-WinEvent -ComputerName $pdc -FilterHashtable @{LogName='Security'; Id=4740; StartTime=(Get-Date).AddDays(-1)} |
  Select-Object TimeCreated, @{n='Cuenta';e={$_.Properties[0].Value}}, @{n='Equipo';e={$_.Properties[1].Value}}
```

Con el equipo de origen, busca allí 4625, credenciales guardadas (`cmdkey /list`), servicios, tareas programadas, unidades asignadas, sesiones RDP desconectadas y correo en el móvil. Si el equipo está vacío, sigue 4776 y 4771 en el DC (IP de origen).

## Inicio de sesión y Kerberos

| Síntoma | Revisar |
|---------|---------|
| `KRB_AP_ERR_SKEW` | Hora |
| `KDC_ERR_S_PRINCIPAL_UNKNOWN` | SPN ausente o duplicado |
| `KRB_AP_ERR_MODIFIED` | SPN en otra cuenta o contraseña sin replicar |
| `KDC_ERR_ETYPE_NOTSUPP` | RC4 frente a AES: [kerberos-cuentas-servicio.md](kerberos-cuentas-servicio.md) |
| Falla solo con algunos usuarios | Demasiados grupos (ver abajo), Protected Users |
| Confianza de la estación de trabajo rota | `Test-ComputerSecureChannel -Repair -Credential (Get-Credential)` en ese equipo |

Demasiados grupos son dos límites distintos:

- **Token de acceso**: 1024 SID, unos 1010 grupos propios contando anidados y `sIDHistory`. Error `0xC000015A` en 4625. No se amplía: hay que reducir grupos.
- **Ticket de Kerberos** (`MaxTokenSize`, 48 000 bytes por defecto): tamaño aproximado = 1200 + 40d + 8s, con *d* = universales de otros dominios más `sIDHistory`, y *s* = el resto. Más de 48 000 da problemas con IIS.

```powershell
nltest /dsgetdc:contoso.com /force
nltest /sc_verify:contoso.com
klist ; klist get cifs/srv01.contoso.com
```

## SYSVOL y DFSR

Síntomas: GPO distintas según el DC, falta el recurso SYSVOL, evento 2213 (apagado sucio, espera `ResumeReplication`) o 4012 (sin conexión más allá de `MaxOfflineTimeInDays`).

- **Un DC dañado**: sincronización **no autoritativa** en ese DC: `msDFSR-Enabled=FALSE` en su `CN=SYSVOL Subscription`, replicar, `dfsrdiag pollad`, evento 4114, volver a `TRUE`, replicar, `dfsrdiag pollad`, eventos 4614 y 4604.
- **Todos dañados** (única situación para una autoritativa): `msDFSR-Options=1` preferentemente en el emulador de PDC, y no autoritativa en los demás. El evento 4602 confirma el primario. Copia antes `\\DC\SYSVOL`.

Pasos exactos: `microsoft_docs_fetch(url="https://learn.microsoft.com/troubleshoot/windows-server/group-policy/force-authoritative-non-authoritative-synchronization")`

## GPO que no se aplica

1. `gpresult /h gp.html /f` en el equipo: aplicada, denegada y por qué.
2. OU correcta, vínculo habilitado, filtro de seguridad y WMI, lectura del equipo.
3. Coincidencia de versión entre AD y SYSVOL: `Get-GPO -Name X | Select-Object -ExpandProperty Computer`.
4. Acceso a `\\contoso.com\SYSVOL` desde el equipo.
5. Registro `Microsoft-Windows-GroupPolicy/Operational`.

Si el resultado varía entre equipos o DC: [gpo-diagnostico.md](gpo-diagnostico.md).

## Rendimiento de un DC

Contadores `NTDS` y `Security System-Wide Statistics`; `perfmon` con el conjunto "Active Directory Diagnostics"; consultas LDAP costosas con el evento 1644 (`15 Field Engineering` en 5 de forma temporal).

## Consultar

- `microsoft_docs_search(query="Active Directory replication troubleshooting repadmin errors")`
- `microsoft_docs_fetch(url="https://learn.microsoft.com/troubleshoot/windows-server/active-directory/troubleshoot-adreplication-guidance")`
