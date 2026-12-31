# Despliegue y migración de controladores de dominio

## Antes de tocar nada

```powershell
dcdiag /e /c /v > dcdiag.txt
repadmin /replsummary
repadmin /showrepl * /csv > showrepl.csv
netdom query fsmo
dfsrmig /getglobalstate     # ejecutar en el emulador de PDC
dfsrmig /getmigrationstate
Get-ADObject (Get-ADRootDSE).schemaNamingContext -Properties objectVersion | Select-Object objectVersion
```

No continúes con errores de replicación, DNS o SYSVOL. Haz una copia del estado del sistema de dos DC por dominio.

Requisitos para incorporar Windows Server 2025:

- Nivel funcional de dominio y bosque 2016 o superior.
- SYSVOL por DFSR (`dfsrmig` en estado `Eliminated`, 3).
- Dependencias revisadas: RC4, NTLMv1, LDAP sin firmar, aplicaciones con DC fijo por nombre o IP, dispositivos no Windows con keytab.
- Los DC con Server 2025 no emiten TGT con RC4.

## Bosque nuevo

```powershell
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools
Test-ADDSForestInstallation -DomainName corp.contoso.com -InstallDns
Install-ADDSForest -DomainName corp.contoso.com -DomainNetbiosName CORP -InstallDns
```

Usa un subdominio de un dominio propio, no `.local` ni un nombre de una sola etiqueta. Los cmdlets piden la contraseña DSRM: no la pongas en texto plano en un script.

## DC adicional

```powershell
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools
$p = @{ DomainName = 'corp.contoso.com'; SiteName = 'Sede-Central'; InstallDns = $true; Credential = (Get-Credential) }
Test-ADDSDomainControllerInstallation @p
Install-ADDSDomainController @p
```

La primera promoción con un SO más nuevo ejecuta `adprep` automáticamente y extiende el esquema: es irreversible y necesita Schema Admins y Enterprise Admins de forma temporal. No uses `-SkipPreChecks`.

Validar cada DC antes del siguiente:

```powershell
dcdiag /s:DC03 /v
repadmin /showrepl DC03
net view \\DC03          # deben aparecer SYSVOL y NETLOGON
nltest /dsgetdc:corp.contoso.com /force
```

## Actualizar un dominio (secuencia recomendada)

1. Salud limpia, copias y prueba de restauración.
2. Agregar los DC nuevos; preferir instalación limpia a actualización in situ.
3. Esperar replicación y validar DNS, SYSVOL y autenticación.
4. Transferir FSMO; reconfigurar la hora en el nuevo PDC raíz.
5. Mover dependencias: DNS de clientes y DHCP, LDAP de aplicaciones, Entra Connect, sensores, copias, NPS.
6. Apagar el DC viejo unos días antes de degradarlo, muy por debajo de la vigencia de desecho (tombstone).
7. Degradar, limpiar metadatos si hace falta y retirar.
8. Subir los niveles funcionales al final, tras confirmar que no quedan DC antiguos.

## SYSVOL de FRS a DFSR

```powershell
dfsrmig /setglobalstate 1   # Prepared
dfsrmig /setglobalstate 2   # Redirected
dfsrmig /setglobalstate 3   # Eliminated: sin vuelta atrás
```

Pasa al estado siguiente solo cuando `dfsrmig /getmigrationstate` indique que todos los DC alcanzaron el actual.

## Degradar y limpiar

```powershell
Test-ADDSDomainControllerUninstallation
Uninstall-ADDSDomainController -DemoteOperationMasterRole
```

Si el DC ya no arranca: elimina su cuenta de equipo en Usuarios y equipos (limpia metadatos automáticamente), después su objeto en Sitios y servicios y sus registros DNS (NS, SRV, CNAME en `_msdcs`). `ntdsutil "metadata cleanup"` es la vía manual. No desinstales el rol con DISM en un DC activo: impide el arranque normal.

## Renombrar un dominio o bosque

Operación de alto riesgo e infrecuente: evalúa primero si una fusión o reestructuración realmente la necesita (muchas veces basta una confianza). Usa `rendom.exe` (viene en las herramientas de soporte) solo tras una copia completa del bosque y con todos los DC en Windows Server soportado.

Fases generales (consulta la guía de Microsoft antes de ejecutar, los detalles de cada cambio varían según versión y topología):

1. Generar la descripción actual del bosque con `rendom /list` y editar el XML resultante con los nombres nuevos (DNS y NetBIOS).
2. Subir el plan (`rendom /upload`), verificar en cada DC que lo recibió, y preparar (`rendom /prepare`) antes de ejecutar.
3. Ejecutar (`rendom /execute`): cada DC se reinicia y aplica el cambio; es la fase irreversible.
4. Reparar GPO y vínculos con `gpfixup /olddns:<nombre_viejo> /newdns:<nombre_nuevo> [/oldnb:<netbios_viejo> /newnb:<netbios_nuevo>] /dc:<dc>` — sin esto, las GPO y SYSVOL quedan con rutas al nombre anterior.
5. Reparar confianzas y objetos de dominio con `rendom /clean` al final, tras confirmar que todo replica y resuelve con el nombre nuevo.
6. Renombrar certificados, SPN fijos por nombre, cadenas de conexión de aplicaciones, Entra Connect y cualquier sufijo UPN que dependía del nombre anterior.

Qué no cambia solo: el nombre NetBIOS de cada DC individual (usa `netdom renamecomputer` aparte si hace falta) y cualquier documentación o runbook con el nombre viejo.

## Mover cuentas a otro dominio o bosque

Primero pregunta si hace falta: con una confianza de bosque muchas fusiones no necesitan migrar.

**ADMT 3.2 está obsoleto**: soporte de mejor esfuerzo, sin correcciones de seguridad, y no se actualizó para Windows 10, Windows 11 ni Server 2012 R2 en adelante. Exige rebajar defensas:

| Necesita | Consecuencia |
|----------|--------------|
| Credential Guard deshabilitado en su servidor | Instálalo en el DC de destino, donde tampoco hace falta delegación sin restricciones |
| LSA protegida deshabilitada para el servidor de contraseñas (PES) | Alternativa: contraseña nueva por usuario |
| TLS 1.0 en el SQL que use | Instancia local y temporal |
| Perfiles: solo hasta Windows 7 y 2008 R2 | Perfil nuevo, con OneDrive para los datos |

Alternativas: herramienta comercial con soporte, o crear cuentas nuevas desde RR. HH. y traspasar accesos por función.

1. Inventaria y **limpia antes**: no migres cuentas inactivas ni grupos vacíos.
2. Confianza con filtrado de SID; desactivarlo para usar sIDHistory es temporal y con fecha de cierre.
3. Piloto con un departamento completo: usuarios, equipos, aplicaciones y permisos.
4. Migra grupos, luego usuarios, luego equipos. Deshabilita la cuenta de origen al terminar cada uno.
5. Traduce las ACL al SID nuevo y **después** elimina sIDHistory: dejarlo es un privilegio oculto permanente.
6. Reactiva el filtrado, retira la confianza y apaga el origen con copia guardada.
7. Revisa Entra Connect: el ancla de cada cuenta (`ms-DS-ConsistencyGuid`) debe conservarse o se duplicará en la nube.

Fuente: [directiva de soporte y problemas de ADMT](https://learn.microsoft.com/troubleshoot/windows-server/active-directory/support-policy-and-known-issues-for-admt).

## Migrar GPO entre dominios o bosques

ADMT no traduce el contenido de las GPO: una copia directa entre dominios deja referencias rotas (SID de grupos en el filtrado de seguridad, rutas UNC de redirección de carpetas e instalación de software, DACL del propio GPO).

1. Haz backup de cada GPO de origen (`Backup-GPO` o desde la consola).
2. Crea o edita una **tabla de migración** (`.migtable`, es XML) con el Editor de tablas de migración de GPMC: abre **Herramientas → Editor de tablas de migración**, usa **Rellenar desde GPO** para detectar los SID y rutas UNC que el GPO referencia, y asigna cada uno a su equivalente en el dominio destino. Crea antes los grupos/rutas destino: la tabla no los crea, solo traduce referencias.
3. Importa con `Import-GPO -BackupGpoName <nombre> -TargetName <nombre> -Path <ruta_backup> -MigrationTable <ruta.migtable>` (o el asistente de importación de GPMC), no con una copia de archivos cruda.
4. Después de importar: vuelve a vincular a las OU correspondientes (los vínculos no se preservan en una importación a un GPO nuevo), reasigna los filtros WMI si los tenía, y revisa el filtrado de seguridad y la delegación si no usaste tabla de migración para la DACL del GPO.
5. Valida con `Get-GPOReport` en destino contra el reporte del original antes de dar la migración por cerrada.

Fuente: [copia de seguridad, restauración, migración y copia de GPO](https://learn.microsoft.com/windows-server/identity/ad-ds/manage/group-policy/group-policy-backup-restore).

## Consultar

- `microsoft_docs_search(query="Install-ADDSForest Install-ADDSDomainController Install AD DS PowerShell examples promote")`
- `microsoft_docs_fetch(url="https://learn.microsoft.com/windows-server/identity/ad-ds/plan/identifying-your-functional-level-upgrade")`
- `microsoft_docs_search(query="migrate SYSVOL FRS to DFSR dfsrmig")`
- `microsoft_docs_search(query="rendom domain rename gpfixup administering active directory domain rename")`
- `microsoft_docs_fetch(url="https://learn.microsoft.com/windows-server/identity/ad-ds/manage/group-policy/group-policy-backup-restore")`
