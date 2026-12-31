# Ataques a AD: condición, detección y corrección

Mapa defensivo: qué condición aprovecha cada técnica, qué rastro deja y qué la cierra. No incluye cómo ejecutarlas. Úsalo para priorizar hallazgos, cubrir huecos de detección y redactar informes.

## Reconocimiento y enumeración

Es la fase previa a cualquier ataque de la tabla siguiente: casi todas las herramientas de esta sección (nmap, smbclient, smbmap, rpcclient, enum4linux-ng, kerbrute) solo necesitan una sesión nula o ningún acceso al dominio. Que funcionen ya es, en sí mismo, un hallazgo de endurecimiento, antes de que se saque ningún dato.

| Técnica | Condición que la permite | Rastro | Cierre | Comprobar con |
|---------|--------------------------|--------|--------|---------------|
| Escaneo de puertos y servicios (T1046) | Puertos del DC (88, 135, 139, 389, 445...) alcanzables desde fuera del segmento de administración | Picos de conexiones a muchos puertos desde un mismo origen en poco tiempo, en NetFlow o en el firewall del DC | Firewall delante de los DC; solo administración habla con esos puertos | [firewall-dc](firewall-dc.md) |
| Descubrimiento de SO/dominio por SMB (sesión nula) | Sesión nula SMB permitida (`RestrictAnonymous` débil) | 4624 tipo 3 con cuenta `ANONYMOUS LOGON` | `RestrictAnonymous=2`; firma SMB obligatoria | `Get-ADConfiguracionDominio`; [proteccion-credenciales](proteccion-credenciales.md) |
| Enumeración de recursos compartidos (T1135) | Permiso de lectura a `Everyone` o `ANONYMOUS LOGON` sobre un share, o sesión nula | 5140 (objeto de red accedido) con la cuenta `ANONYMOUS LOGON`, o de un usuario sin motivo de negocio para ese share | Retirar `Everyone`/`Anonymous` de las ACL de los shares; revisar SYSVOL y NETLOGON primero | Revisión de ACL de shares |
| Enumeración de usuarios por RPC anónimo (`rpcclient`, `enum4linux-ng`) (T1087.002) | Sesión nula + `RestrictRemoteSAM` sin exigir administrador | 4624 tipo 3 `ANONYMOUS LOGON` seguido de muchas consultas a RID consecutivos (`queryuser`) desde el mismo origen | `RestrictAnonymous=2` y `RestrictRemoteSamToAdministrators`; filtrar 135/445 fuera de administración | `Get-ADConfiguracionDominio` |
| Enumeración de usuarios por Kerberos (`kerbrute userenum`) (T1087.002) | Puerto 88 alcanzable; nada vigila el volumen de peticiones | Muchos 4768 con código `0x6` (`KDC_ERR_C_PRINCIPAL_UNKNOWN`) desde un mismo origen en poco tiempo. No genera 4625 ni bloquea cuentas: es una petición de TGT sin contraseña, no un inicio de sesión fallido | No se puede deshabilitar sin romper Kerberos; detectar por volumen/velocidad, no por el evento en sí | Regla de volumen sobre 4768 en el SIEM; [auditoria-eventos](auditoria-eventos.md) |
| Enumeración de política de contraseñas (`getdompwinfo`, `--pass-pol`) (T1201) | Sesión nula permitida | 4624 tipo 3 `ANONYMOUS LOGON` | Misma fila de sesión nula de arriba | `Get-ADConfiguracionDominio` |

El rociado de contraseñas que suele seguir a esta enumeración (probar una contraseña contra la lista de usuarios encontrada) ya está cubierto como **Rociado de contraseñas (T1110.003)** en la tabla de abajo — no se repite aquí. Nota aparte sobre `kerbrute`: solo su modo `userenum` es silencioso en el sentido anterior; sus modos `passwordspray`, `bruteuser` y `bruteforce` sí generan 4768 y 4771 (preautenticación fallida) y pueden bloquear cuentas, igual que cualquier otro rociado — pero, como son fallos de Kerberos y no de inicio de sesión, **no** generan el 4625 que sí espera una regla pensada solo para NTLM.

## Robo de credenciales

| Técnica | Condición que la permite | Rastro | Cierre | Comprobar con |
|---------|--------------------------|--------|--------|---------------|
| Kerberoasting (T1558.003) | Cuenta de usuario con SPN y contraseña débil | 4769 con cifrado `0x17`, muchos SPN desde un origen | gMSA; AES; contraseña larga | `Get-ADSpnUsuarios` |
| AS-REP Roasting (T1558.004) | Cuenta sin preautenticación | 4768 con tipo de preautenticación 0 | Quitar la marca | `Get-ADCuentasRiesgo` |
| DCSync (T1003.006) | Derechos de replicación fuera de los DC | 4662 con los GUID de replicación desde quien no es DC | Retirar el derecho | `Get-ADPermisosDCSync`, `Get-ADEventosCriticos` |
| Copia de `Ntds.dit` (T1003.003) | Acceso a un DC, a su copia o a su disco virtual | 4688 o 1 de Sysmon con `ntdsutil`, `vssadmin`; 325 y 327 de ESENT | Copias e hipervisor como Tier 0 | Revisión de copias e hipervisor |
| Contraseñas en GPO (T1552.006) | `cpassword` en SYSVOL | Lectura de XML en SYSVOL (5145) | Borrar el XML **y rotar** | `Export-GPOAuditoria` |
| Rociado de contraseñas (T1110.003) | Contraseñas comunes, sin umbral | Muchos 4771 `0x18` o 4776 de un origen, uno por cuenta | Password Protection, bloqueo inteligente | Consulta en el SIEM |
| Memoria de LSASS (T1003.001) | Administrador local en un equipo con sesión privilegiada | 10 de Sysmon sobre `lsass.exe` | LSA protegida, Credential Guard, niveles | `Test-ADProteccionCredenciales` |

## Retransmisión y suplantación

| Técnica | Condición | Rastro | Cierre |
|---------|-----------|--------|--------|
| Autenticación forzada (T1187) | Cola de impresión u otros RPC accesibles en un DC | 4624 tipo 3 con NTLM de la cuenta del DC **desde otra IP** | Deshabilitar la cola, filtrar RPC, exigir firma |
| Envenenamiento y retransmisión (T1557.001) | LLMNR o NBT-NS activos, sin firma | Respuestas LLMNR de equipos que no son DNS | [proteccion-credenciales](proteccion-credenciales.md) |
| Pass-the-Hash (T1550.002) | Misma contraseña local en varios equipos, NTLM | 4624 tipo 3 con NTLM entre estaciones; 4624 tipo 9 | LAPS, denegar red a cuentas locales |
| Pass-the-Ticket (T1550.003) | Ticket robado de memoria | Mismo usuario desde dos IP con pocos minutos | Credential Guard, TGT corto en Tier 0 |
| Vale dorado (T1558.001) | Clave de krbtgt robada | 4769 sin 4768 previo; vidas o nombres imposibles | Doble rotación de krbtgt: [respuesta-incidentes](respuesta-incidentes.md) |
| Vale plateado (T1558.002) | Clave de una cuenta de servicio | Casi nada en el DC: buscar 4624 en el servidor sin 4769 | Rotar esa cuenta; gMSA |

## Escalada por configuración

| Técnica | Condición | Rastro | Cierre | Comprobar con |
|---------|-----------|--------|--------|---------------|
| Delegación sin restricciones | Servidor que no es DC con esa marca | 4624 de cuentas privilegiadas en él | Delegación restringida; cuentas no delegables | `Get-ADCuentasRiesgo` |
| RBCD | Escritura en un equipo, más cuota de equipos | 5136 de `msDS-AllowedToActOnBehalfOfOtherIdentity`; 4741 | Cuota a 0, limpiar permisos | `Get-ADDelegaciones` |
| Credencial de clave añadida | Escritura en `msDS-KeyCredentialLink` | 5136 de ese atributo; 4768 con certificado | Limpiar permisos y claves | `Get-ADPersistencia` |
| Certificados (T1649) | Plantillas o CA mal configuradas | 4886 y 4887 en la CA; 4768 con certificado | [adcs-adfs-adlds](adcs-adfs-adlds.md) | `Get-ADCSPlantillasRiesgo` |
| Modificar una GPO (T1484.001) | Edición o vínculo delegados | 5136 en `groupPolicyContainer` y `gPLink` | Restringir editores | `Export-GPOAuditoria` |
| Cambio de confianza (T1484.002) | Control del dominio o de la federación | 4706, 4716; cambio de federación en Entra | Vigilar y limitar | `Get-ADConfiguracionDominio` |

## Persistencia

| Técnica | Qué deja | Rastro | Comprobar con |
|---------|----------|--------|---------------|
| Grupo o rol añadido (T1098.007, T1098.003) | Pertenencia | 4728, 4732, 4756; auditoría de Entra | `Get-ADCronologiaCambios`, `Get-EntraRolesPrivilegiados` |
| AdminSDHolder | Permiso que se reaplica cada hora | 5136 en ese objeto | `Get-ADDelegaciones` |
| sIDHistory (T1134.005) | Privilegio invisible en los grupos | 4765, 4766 | `Get-ADCuentasRiesgo` |
| DC falso (T1207) | Cambios inyectados por replicación, sin 5136 | Alta y baja breves de un objeto servidor en `CN=Sites`: 5137, 5141 y 4742 con SPN `GC/` | Metadatos cuyo DC de origen ya no existe |
| Clave maestra en LSASS del DC (T1556.001) | Una contraseña que vale para todas las cuentas | Arranque de servicio o controlador nuevo en un DC: 7045, 4697 | LSA protegida; reinicio y análisis del DC |
| Descriptores alterados | Acceso remoto sin grupo | Cambio de ACL en WMI, Remoting o Registro | `Get-ADDescriptoresRemotos` |
| Suscripción WMI (T1546.003) | Ejecución por evento | 19 a 21 de Sysmon; 5861 de WMI-Activity | Consultar `root\subscription` |
| Credencial en una aplicación (T1098.001) | Secreto o certificado nuevo | Auditoría de Entra: *Add service principal credentials* | `Get-EntraAplicacionesRiesgo` |

Requisitos: 4662 y 5136 exigen la subcategoría de auditoría **y** SACL en los objetos. Sysmon no viene con Windows Server de serie en todas las versiones: confirma que exista. Ver [auditoria-eventos](auditoria-eventos.md).

## ¿Es un hallazgo de verdad?

1. ¿El activo está en el alcance?
2. ¿Otra persona puede reproducir la comprobación?
3. ¿Hay evidencia (DN, SID, permiso, fecha), sin secretos?
4. ¿Qué podría hacer alguien en la práctica y quién es ese alguien?
5. ¿Alcance: un equipo, un dominio, el bosque?
6. ¿Causa: error, proceso débil o control ausente?
7. ¿La corrección tiene dueño y forma de comprobarse?

| Situación | Trátalo como |
|-----------|--------------|
| BloodHound muestra un camino que hoy nadie puede recorrer | Endurecimiento, no "explotable" |
| Cuenta con SPN y contraseña aleatoria larga | Exposición de configuración, gravedad baja |
| Plantilla peligrosa sin permiso de inscripción o con aprobación | Mejora |
| Un grupo amplio puede leer contraseñas de LAPS | Hallazgo alto: el permiso ya es el impacto |
| Varios hallazgos que juntos llegan a Tier 0 | **Un solo** hallazgo encadenado, con la gravedad del final |

Gravedad: alta si toca Tier 0, la autenticación de todo el bosque o a muchas cuentas; media si está acotado o necesita otro paso; baja si es teórico. Separa siempre lo **demostrado** de lo **posible**.

## Cobertura de detección

Para cada fila que te importe: ¿se genera el evento?, ¿llega al SIEM?, ¿hay una regla?, ¿alguien la probó? Si falla la primera, las demás dan igual. Empieza por DCSync, grupos privilegiados, AD CS, `msDS-KeyCredentialLink` y borrado del registro (1102). Reglas ya escritas: [auditoria-eventos](auditoria-eventos.md).

## Fuentes

Identificadores de MITRE ATT&CK. El 2026-12-22 se confirmaron en su web T1110.003, T1557.001, T1134.005 y T1098 con sus subtécnicas; el resto, por conocimiento general: verifica cada uno en `attack.mitre.org` antes de ponerlo en un informe. Validación y clasificación de hallazgos: adaptadas de las skills `finding-validation` y `ad-attack-classes` de Evaluris, solo en su parte defensiva. El comportamiento de `kerbrute` se confirmó el 2026-12-30 en el README de <https://github.com/ropnop/kerbrute>: su modo `userenum` solicita un TGT sin preautenticación y distingue usuarios por el error `PRINCIPAL UNKNOWN` del KDC, generando solo el 4768 y ningún fallo de inicio de sesión; sus modos `passwordspray`, `bruteuser` y `bruteforce` prueban credenciales con preautenticación y, al fallar, generan 4768 y 4771 pero no 4625. Verifica contra una versión reciente antes de depender del detalle exacto.
