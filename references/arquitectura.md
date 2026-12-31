# Arquitectura de Active Directory

## Particiones de la base (NTDS.dit)

| Partición | Alcance | Contenido |
|-----------|---------|-----------|
| Esquema | Bosque | Clases y atributos |
| Configuración | Bosque | Sitios, servicios, plantillas de AD CS, particiones |
| Dominio | Dominio (parcial en GC) | Usuarios, grupos, equipos, OU |
| Aplicación | DC elegidos | `DomainDnsZones`, `ForestDnsZones` |

## Roles FSMO

| Rol | Ámbito | Si falta, falla |
|-----|--------|-----------------|
| Maestro de esquema | Bosque | Extender el esquema |
| Maestro de nombres de dominio | Bosque | Agregar o quitar dominios y particiones |
| Maestro de RID | Dominio | Crear objetos cuando un DC agota su grupo de RID |
| Emulador de PDC | Dominio | Hora, bloqueos, cambios de contraseña preferentes, edición de GPO. Es el que más se nota |
| Infraestructura | Dominio | Referencias entre dominios. Irrelevante si todos los DC son GC o si la papelera está habilitada |

```powershell
netdom query fsmo
# Transferencia ordenada (ambos DC en línea). Cambio: requiere aprobación
Move-ADDirectoryServerOperationMasterRole -Identity DC02 -OperationMasterRole PDCEmulator, RIDMaster, InfrastructureMaster
```

`-Force` toma el rol (seize). Solo si el titular anterior **no volverá a la red**; después hay que limpiar sus metadatos.

## Niveles funcionales

| SO del DC | Nivel 2025 | Nivel 2016 | Nivel 2012 R2 |
|-----------|-----------|-----------|--------------|
| Server 2025 | Sí | Sí | No |
| Server 2016, 2019, 2022 | No | Sí | Sí |
| Server 2012 R2 | No | No | Sí |

- No existen niveles 2019 ni 2022: el máximo con esos SO es 2016.
- El nivel 2016 exige SYSVOL por DFSR. El nivel 2025 (valor 10) habilita páginas de base de datos de 32k, que además es una característica opcional de todo el bosque.
- Fuente: https://learn.microsoft.com/windows-server/identity/ad-ds/active-directory-functional-levels

## Confianzas

| Tipo | Transitiva | Uso |
|------|-----------|-----|
| Primario-secundario, árbol-raíz | Sí, bidireccional | Automáticas dentro del bosque |
| Acceso directo | Sí | Acortar la ruta de autenticación en el bosque |
| Bosque | Sí, entre los dos bosques | Colaboración o fusiones |
| Externa | No | Un dominio concreto de otro bosque |
| Territorio (realm) | Configurable | Kerberos que no es Windows |

```powershell
Get-ADTrust -Filter * | Select-Object Name, Direction, TrustType, ForestTransitive, SelectiveAuthentication, SIDFilteringQuarantined, SIDFilteringForestAware, TGTDelegation
```

Revisar en cada confianza: propietario y motivo, dirección mínima, autenticación selectiva, filtrado de SID activo (`netdom trust ... /quarantine`), `/enablesidhistory` en No y `/enabletgtdelegation` en No. `netdom trust` sin valor en la opción solo muestra el estado. No aplicar cuarentena de SID dentro del mismo bosque: rompe la replicación.

Nomenclatura: el dominio **de confianza** (trusted) contiene las cuentas; el **que confía** (trusting) contiene los recursos.

- Autenticación selectiva en toda confianza que cruce un límite organizativo: el acceso exige además el permiso "Allowed to authenticate" en cada servidor.
- `sIDHistory` con fecha de caducidad en la migración: concede acceso que no se ve al revisar los grupos del destino.
- Un sufijo UPN enrutable para Entra ID se **agrega** al bosque; no hace falta renombrar el dominio.

| DNS entre bosques | Cuándo |
|-------------------|--------|
| Delegación | Subdominio real del espacio de nombres propio |
| Reenviador condicional | Otro bosque o socio con servidores conocidos |
| Zona de rutas internas (stub) | Los servidores autoritativos del destino cambian |
| Zona secundaria | Se necesita una copia local completa |

## Cuándo más de un dominio o bosque

Por defecto, un bosque con un dominio. Otro **bosque** solo por aislamiento de seguridad, separación legal o esquemas incompatibles. Otro **dominio** por límites de replicación o autonomía administrativa, sabiendo que no aísla la seguridad.

## Sitios

- Cada subred con clientes o servidores debe estar asociada a un sitio; si no, el cliente elige un DC cualquiera. Los clientes sin sitio aparecen en `%SystemRoot%\debug\netlogon.log` como `NO_CLIENT_SITE`.
- Intrasitio: notificación casi inmediata. Intersitio: por horario, 180 minutos por defecto y 15 como mínimo, salvo que se habilite la notificación de cambios. La convergencia total suma todos los saltos.
- Deja que el KCC gestione la topología: sin objetos de conexión manuales ni servidores cabeza de puente fijos salvo necesidad demostrada. DFSR (SYSVOL) deriva su topología de la de AD.

```powershell
Get-ADReplicationSite -Filter * ; Get-ADReplicationSubnet -Filter * ; Get-ADReplicationSiteLink -Filter *
nltest /dsgetsite
```

## DNS

- Zonas integradas en AD con actualizaciones dinámicas **seguras**. Registros imprescindibles: `_ldap._tcp.dc._msdcs.<dominio>`, `_kerberos._tcp.<dominio>`, `_gc._tcp.<bosque>` y el CNAME `<GUID>._msdcs.<bosque>` que usa la replicación.
- Los miembros del dominio usan solo DNS internos, nunca uno público como secundario.
- Un DC con DNS apunta a otro DC y a sí mismo; no solo a sí mismo si hay más DC.

```powershell
Resolve-DnsName _ldap._tcp.dc._msdcs.contoso.com -Type SRV
dcdiag /test:dns /e /v
nltest /dsregdns   # vuelve a registrar los SRV del DC (cambio menor)
```

## Hora

Kerberos tolera 5 minutos de desfase por defecto. Solo el emulador de PDC del dominio raíz usa una fuente externa; el resto sigue la jerarquía (`NT5DS`). En DC virtuales, desactiva la sincronización de hora del hipervisor en estado estable.

```powershell
w32tm /query /source ; w32tm /monitor
# En el PDC raíz (cambio):
w32tm /config /manualpeerlist:"ntp1.contoso.com,0x8 ntp2.contoso.com,0x8" /syncfromflags:manual /reliable:yes /update
```

## Puertos hacia un DC

| Puerto | Servicio |
|--------|----------|
| 53 TCP/UDP | DNS |
| 88 TCP/UDP | Kerberos |
| 123 UDP | Hora |
| 135 TCP y 49152-65535 TCP | RPC (LSA, SAM, Netlogon, replicación, DFSR) |
| 389 TCP/UDP, 636 TCP | LDAP, LDAPS |
| 445 TCP | SMB (SYSVOL, GPO) |
| 464 TCP/UDP | Cambio de contraseña Kerberos |
| 3268, 3269 TCP | Catálogo global |
| 9389 TCP | ADWS (módulo de PowerShell y ADAC) |

Qué abrir a clientes, administración y otros DC: [firewall-dc.md](firewall-dc.md).

Detalle: https://learn.microsoft.com/troubleshoot/windows-server/active-directory/config-firewall-for-ad-domains-and-trusts
