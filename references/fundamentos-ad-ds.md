# Fundamentos de AD DS

Para explicar conceptos, formar a alguien o resolver dudas de base. El diseño está en [arquitectura](arquitectura.md); la operación, en [objetos-gpo](objetos-gpo.md).

## Lógico y físico

| Lógico | Qué es |
|--------|--------|
| Partición | Porción de `Ntds.dit` con su propio alcance de replicación: esquema y configuración (todo el bosque), dominio (sus DC), aplicación (la que se elija, p. ej. DNS) |
| Esquema | Definición de clases y atributos. Uno por bosque; extenderlo no se deshace |
| Dominio | Límite de replicación y de administración, con una política de contraseñas predeterminada |
| Árbol | Dominios con espacio DNS contiguo |
| Bosque | Dominios con esquema, configuración y catálogo global comunes. **Es el límite de seguridad** |
| OU | Agrupa para delegar y vincular GPO |
| Contenedor | Solo agrupa: `CN=Users` y `CN=Computers` no admiten GPO |

| Físico | Qué es |
|--------|--------|
| DC | Copia de la base y de SYSVOL; autentica y replica |
| Catálogo global | DC con copia parcial de solo lectura de todo el bosque. Hace falta para pertenencias a grupos universales y búsquedas entre dominios. Recomendación: todos los DC |
| RODC | Solo lectura, para sedes sin seguridad física. No guarda contraseñas salvo las permitidas |
| Sitio y subred | Red bien conectada y sus rangos IP. Sin subred asignada, el cliente puede autenticarse en un DC lejano |

## Qué hay solo en la raíz y qué en cada dominio

| Solo en el dominio raíz | En cada dominio |
|-------------------------|-----------------|
| Maestro de esquema y de nombres de dominio | RID, PDC e infraestructura |
| Enterprise Admins (RID 519) y Schema Admins (518) | Domain Admins (512) y `BUILTIN\Administrators` |

## Contenedores que conviene reconocer

| Contenedor | Contenido | Señal de alerta |
|------------|-----------|-----------------|
| `Builtin` | Grupos locales de dominio integrados | Miembros en Account, Server, Print o Backup Operators |
| `Computers` | Equipos recién unidos | Que se queden ahí: sin GPO propias |
| `ForeignSecurityPrincipals` | Miembros de dominios de confianza | SID sin resolver |
| `Managed Service Accounts` | gMSA y dMSA | dMSA que nadie reconoce |
| `Domain Controllers` | Única OU de fábrica | DC movidos fuera: pierden sus GPO |
| `LostAndFound` | Objetos cuyo contenedor se borró en otro DC | Cualquier cosa |
| `System` | AdminSDHolder, GPO, confianzas, DNS heredado | Permisos no predeterminados |

Los tres últimos y otros solo se ven con *Características avanzadas*.

## Ámbito de los grupos

| Ámbito | Puede contener | Da permisos en | Uso |
|--------|----------------|----------------|-----|
| Global | Cuentas y globales de **su** dominio | Todo el bosque y dominios que confían | Personas por función |
| Dominio local | Cualquiera del bosque y de confianza | **Su** dominio | Permiso sobre un recurso |
| Universal | Cuentas, globales y universales del bosque | Todo el bosque y dominios que confían | Unir globales de varios dominios |
| Local de equipo | Casi cualquiera | Ese equipo | Evitarlo como control central |

Patrón AGDLP: cuenta → global (función) → dominio local (permiso) → recurso. Los de **distribución** no dan permisos. Cambiar de ámbito exige pasar por universal.

## Elegir cuenta de servicio

| Tipo | Contraseña | Equipos | Desde |
|------|------------|---------|-------|
| Usuario con SPN | Manual | Cualquiera | Evitar |
| sMSA | Automática | Uno | 2008 R2 |
| gMSA | Automática, legible por los hosts autorizados | Varios | 2012 |
| dMSA | Ligada al equipo; sustituye a una cuenta existente | Los autorizados | 2025 |

Detalle y riesgos en [kerberos-cuentas-servicio](kerberos-cuentas-servicio.md).

## Confianzas

| Tipo | Transitiva | Cuándo |
|------|------------|--------|
| Principal-secundario y raíz de árbol | Sí | Automáticas dentro del bosque |
| Acceso directo | Sí | Acortar el recorrido entre dominios lejanos del bosque |
| Bosque | Sí, entre los dos bosques | Fusiones; admite autenticación selectiva |
| Externa | No | Un dominio concreto de otro bosque |
| Dominio Kerberos | Configurable | Kerberos que no es Windows |

**Dirección**: si A confía en B, los usuarios de B pueden acceder a A. La confianza permite autenticar; el acceso lo sigue dando un permiso.

## Herramientas

| Herramienta | Para qué |
|-------------|----------|
| ADAC (`dsac`) | Objetos, PSO, papelera, directivas y silos de autenticación. Su historial enseña el PowerShell equivalente |
| Usuarios y equipos (`dsa.msc`) | Objetos y delegación |
| Sitios y servicios (`dssite.msc`) | Topología y replicación |
| Dominios y confianzas (`domain.msc`) | Confianzas, sufijos UPN, niveles funcionales |
| ADSI Edit (`adsiedit.msc`) | Atributos en bruto: sin red de seguridad |
| Windows Admin Center | Consola web. No instalarla en un DC |
| `repadmin`, `dcdiag`, `nltest`, `klist`, `setspn`, `dsacls` | Diagnóstico. `setspn -S` y `dsacls` con argumentos también cambian |

## Borrado y recuperación en una frase

Con la papelera, un objeto borrado vuelve entero durante la vida de los objetos eliminados (180 días en bosques nuevos). No deshace **cambios** en objetos que siguen vivos: para eso hace falta la copia. Ver [backup-recuperacion](backup-recuperacion.md).

## Confusiones frecuentes

- **Entra ID no es AD en la nube**: no hay OU, GPO, LDAP ni Kerberos nativo de dominio. Ver [entra-id](entra-id.md).
- **El dominio no aísla**: quien controla un dominio puede llegar al bosque.
- **El PDC sigue importando**: hora, bloqueos y edición de GPO pasan por él.
- **Los permisos no se suman a las GPO**: una GPO configura; una ACL autoriza.
- **`adminCount=1` no significa que sea administrador hoy**, sino que lo fue o lo es.

## Fuentes

Módulos de Learn de fundamentos de AD DS y de diseño de bosques: [formacion-learn](formacion-learn.md).
