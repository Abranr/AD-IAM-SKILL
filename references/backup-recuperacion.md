# Copia de seguridad y recuperación

## Qué herramienta según el daño

| Situación | Vía |
|-----------|-----|
| Objetos borrados, papelera habilitada | `Restore-ADObject` |
| Objetos borrados, sin papelera | Restauración autoritativa desde copia |
| Atributos cambiados por error | Copia montada con `dsamain` y comparar; la papelera no deshace cambios |
| Un DC perdido, otros sanos | Limpiar metadatos y promover uno nuevo; no hace falta copia |
| GPO dañada | `Restore-GPO` |
| Dominio o bosque comprometido o destruido | Plan de recuperación del bosque |

## Papelera de reciclaje

Irreversible una vez habilitada. Conserva atributos y pertenencias durante la vigencia (180 días en bosques modernos).

```powershell
Get-ADOptionalFeature -Filter 'Name -eq "Recycle Bin Feature"' | Select-Object Name, EnabledScopes
Enable-ADOptionalFeature 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target contoso.com   # cambio
# Buscar y restaurar: primero la OU, luego su contenido
Get-ADObject -LDAPFilter '(&(isDeleted=TRUE)(sAMAccountName=ana*))' -IncludeDeletedObjects -Properties lastKnownParent, whenChanged
Restore-ADObject -Identity <GUID>
```

Vigencia de desecho (vacío equivale a 60 días):

```powershell
(Get-ADObject "CN=Directory Service,CN=Windows NT,CN=Services,$((Get-ADRootDSE).configurationNamingContext)" -Properties tombstoneLifetime).tombstoneLifetime
```

## Copias

- Estado del sistema o servidor completo, al menos dos DC por dominio, a diario, con una copia sin conexión o inmutable.
- Una copia más antigua que la vigencia de desecho no sirve para restaurar un DC.
- El evento 2089 (Directory Service) avisa de particiones sin copia durante la mitad de la vigencia de desecho. Es demasiado tarde como control: vigila la antigüedad con `Get-ADConfiguracionDominio.ps1`.
- Las instantáneas de VM no sustituyen a la copia.
- Quien accede a la copia de un DC tiene los hashes de todo el dominio: es Tier 0.

```powershell
wbadmin start systemstatebackup -backupTarget:E: -quiet
wbadmin get versions
repadmin /showbackup *
```

Contraseña DSRM: conocida, única por DC y accesible sin AD. Windows LAPS puede administrarla.

## Restaurar un DC

1. **No autoritativa** (predeterminada): arrancar en DSRM (`bcdedit /set safeboot dsrepair`), `wbadmin start systemstaterecovery -version:<id>`, quitar `safeboot` (`bcdedit /deletevalue safeboot`), reiniciar. El DC se pone al día por replicación.
2. **Autoritativa** (recuperar objetos borrados): igual, pero antes de reiniciar en modo normal:

```
ntdsutil
activate instance ntds
authoritative restore
restore object "CN=Ana Ruiz,OU=Ventas,DC=contoso,DC=com"
quit
quit
```

Usa `restore object` por cada objeto borrado. `restore subtree "OU=..."` devuelve **todo** el contenido de la OU al día de la copia, incluidas contraseñas, pertenencias y permisos: solo si se borró la OU casi entera. Los contenedores superiores borrados se restauran también, de forma explícita.

Revisa después las pertenencias a grupos y los archivos `.ldf` de vínculos que genera `ntdsutil`.

## Recuperación del bosque (resumen)

Solo con un plan ensayado y, si hay intrusión, con respuesta a incidentes. Orden según la guía de Microsoft:

1. Aislar. Elegir una copia **confiable** de un DC con escritura por dominio, empezando por el dominio raíz.
2. Restaurar AD DS de forma no autoritativa y SYSVOL de forma autoritativa (solo en ese primer DC).
3. Verificar los datos antes de conectarlo a nada.
4. Si hubo ataque: restablecer cuentas administrativas; rehacer gMSA y claves KDS si pudieron exponerse (Golden gMSA).
5. Tomar los FSMO y limpiar los metadatos de los demás DC.
6. DNS: apuntar a sí mismo en la raíz, limpiar NS y SRV.
7. Subir el grupo de RID en 100 000 e invalidar el actual.
8. Restablecer dos veces la cuenta de equipo del DC y krbtgt; contraseñas de confianza si hubo intrusión.
9. Quitar el GC si hay varios dominios, y volver a agregarlo después.
10. Hora en el PDC raíz, unir los DC restaurados en red aislada, validar con `repadmin /replsum` y `dcdiag /v`.
11. Nueva copia y promover el resto desde cero.

`Reset-ComputerMachinePassword` en un DC rompe su replicación con los demás: solo en este escenario.

Prueba anual como mínimo: restaurar en red aislada, medir el tiempo y corregir el documento. El plan, las credenciales y las claves de las copias deben estar disponibles sin AD.

## Entra ID

- Usuarios, grupos, aplicaciones, unidades administrativas, directivas de acceso condicional y ubicaciones con nombre pasan 30 días en eliminación temporal. Restaura las directivas en solo informe.
- Lo **modificado** no va a la papelera: usa Microsoft Entra Backup and Recovery para los objetos admitidos, o la exportación de `Export-IAMLineaBase.ps1`.
- Los secretos de aplicaciones y los métodos de autenticación de los usuarios no se recuperan: hay que volver a crearlos.

## Consultar

- `microsoft_docs_fetch(url="https://learn.microsoft.com/windows-server/identity/ad-ds/manage/forest-recovery-guide/ad-forest-recovery-perform-initial-recovery")`
- `microsoft_docs_search(query="Active Directory forest recovery guide krbtgt password reset")`
- `microsoft_docs_search(query="recover from golden gMSA attack")`
