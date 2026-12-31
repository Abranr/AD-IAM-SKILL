# Descriptores de seguridad y SDDL

Para leer una ACL, entender una delegación o buscar permisos dejados a propósito fuera de los grupos.

## Partes

Un descriptor tiene propietario (`O:`), grupo (`G:`), DACL (`D:`, quién puede) y SACL (`S:`, qué se audita). El **propietario** puede cambiar la DACL aunque no figure en ella.

```
(tipo;marcas;derechos;GUID objeto;GUID heredado;SID)
(OA;CI;RPWP;bf9679c0-0de6-11d0-a285-00aa003049e2;;S-1-5-21-…-1105)
```

El ejemplo permite leer y escribir `member` en el objeto y sus hijos.

| Tipo | | Marca | | Derecho en AD | |
|------|--|-------|--|---------------|--|
| `A` | Permitir | `CI` | Hereda en contenedores | `GA` | Control total |
| `D` | Denegar | `OI` | Hereda en objetos | `RP` / `WP` | Leer / escribir propiedad |
| `OA` | Permitir sobre un GUID | `NP` | No propagar más | `CR` | Derecho extendido |
| `OD` | Denegar sobre un GUID | `IO` | Solo para herencia | `SW` | Escritura validada |
| `AU` | Auditar | `ID` | Heredada | `CC` / `DC` | Crear / borrar hijos |
| `OU` | Auditar sobre un GUID | `SA` / `FA` | Éxitos / fallos | `WD` / `WO` | Cambiar permisos / propietario |

| Alias de SID | Quién | Alias | Quién |
|--------------|-------|-------|-------|
| `SY` | SYSTEM | `DA`, `EA` | Domain y Enterprise Admins |
| `BA`, `BU` | Administradores, Usuarios | `DU`, `DC`, `DD` | Usuarios, equipos y controladores del dominio |
| `AU` | Usuarios autenticados | `CO`, `PS` | Propietario creador, el propio objeto |
| `WD` | **Todos** (Everyone) | `AO`, `SO`, `PO`, `BO` | Operadores de cuentas, servidores, impresión y copia |

Cuidado: `WD` es "cambiar permisos" en el tercer campo y "Todos" en el sexto; `DC` y `AU` también cambian de sentido según el campo.

**Orden de evaluación**: denegar explícito, permitir explícito, denegar heredado, permitir heredado. Un permiso explícito gana a una denegación heredada.

## Derechos que equivalen a tomar el objeto

| Derecho | Sobre | Qué permite |
|---------|-------|-------------|
| `GA`, `WD`, `WO` | Cualquiera | Todo, directa o indirectamente |
| Restablecer contraseña `00299570-246d-11d0-a768-00aa006e0529` | Usuario | Entrar como él |
| Escribir `member` | Grupo | Meterse en él |
| Escribir `msDS-KeyCredentialLink` | Usuario o equipo | Añadir una clave e iniciar sesión sin su contraseña |
| Escribir `msDS-AllowedToActOnBehalfOfOtherIdentity` | Equipo | Suplantar a usuarios ante él (RBCD) |
| Escribir `servicePrincipalName` | Usuario | Volverlo objetivo de Kerberoasting |
| Get-Changes y Get-Changes-All | Raíz del dominio | Replicar todas las contraseñas (DCSync) |
| Escribir `gPLink` | OU, sitio o dominio | Aplicar una GPO propia a lo que contiene |
| Crear hijos | OU | Crear cuentas; con dMSA mal acotadas, escalar |

`Get-ADDelegaciones.ps1` los clasifica; `Get-ADPermisosDCSync.ps1` detalla la raíz.

## Leer sin modificar

```powershell
(Get-ADObject 'OU=Ventas,DC=contoso,DC=com' -Properties nTSecurityDescriptor).nTSecurityDescriptor.Access |
  Where-Object { -not $_.IsInherited } | Select-Object IdentityReference, ActiveDirectoryRights, ObjectType, AccessControlType
ConvertFrom-SddlString -Sddl $sddl -Type ActiveDirectoryRights    # SDDL en bruto a texto
dsacls 'OU=Ventas,DC=contoso,DC=com'                              # sin mas argumentos solo lee
```

## Persistencia fuera de AD

Quien fue administrador puede dejar acceso sin tocar ningún grupo, en el descriptor de otros componentes. No aparece en un informe de grupos y sobrevive a reinicios.

| Dónde | Qué concede | Lo normal |
|-------|-------------|-----------|
| Configuración de sesión de PowerShell Remoting | Consola remota | Administradores y Usuarios de administración remota |
| Espacio `root\cimv2` de WMI | Ejecución remota | Administradores; el resto sin habilitación remota (`0x20`) |
| `winreg` y las claves `JD`, `Skew1`, `GBG`, `Data` de LSA | Leer secretos del equipo a distancia | SYSTEM y administradores |
| Servicios (`sc sdshow <servicio>`) | Reconfigurar y ejecutar como SYSTEM | Administradores |
| AdminSDHolder | Control de todas las cuentas protegidas, reaplicado cada hora | Ver [seguridad-tier0](seguridad-tier0.md) |

`Get-ADDescriptoresRemotos.ps1` revisa los tres primeros en DC y servidores. Si aparece una cuenta normal en un DC, trátalo como indicio de compromiso: conserva la evidencia **antes** de corregir y sigue [respuesta-incidentes](respuesta-incidentes.md).

## Corregir

1. Guarda el descriptor actual en SDDL: es la única reversión fiable.
2. Averigua quién y cuándo: metadatos de replicación (`Get-ADCronologiaCambios.ps1`) y evento 5136.
3. Retira la entrada concreta; no "restaures los valores predeterminados" de una OU con delegaciones legítimas.
4. Comprueba con el mismo comando de lectura.

## Fuentes

- `microsoft_docs_search(query="ACE strings SDDL ds_rights control access")`
- `microsoft_docs_search(query="Active Directory extended rights schema User-Force-Change-Password")`
