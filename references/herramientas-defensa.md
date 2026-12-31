# Herramientas ofensivas leídas en defensa

Son herramientas **ofensivas**. Aquí no está cómo atacar con ellas, sino cómo usar lo que ven para corregir y detectar: qué comprueba cada una (todo lectura), qué configuración delata cada hallazgo, a qué corrección y a qué detección lleva. La sintaxis de ataque (rociado, volcado, retransmisión) no está aquí a propósito; para una prueba de intrusión autorizada, el plugin `ad-arsenal` o `ad-pentest` la documenta con su OPSEC. Mapa general de ataques: [ataques-deteccion](ataques-deteccion.md).

## BloodHound y SharpHound

BloodHound dibuja los caminos de ataque de AD y Entra como un grafo. En defensa sirve para lo contrario: ver qué permiso cortar para que desaparezcan más caminos hacia Tier 0.

### Recolectar sin riesgo

SharpHound lee; no escribe en el directorio. Es una herramienta de reconocimiento, y sus interacciones con el registro son de solo lectura: no crea, modifica ni elimina claves para cambiar la configuración de Windows ni establecer persistencia. La mayor parte la obtiene por LDAP: de forma predeterminada, cualquier usuario autenticado puede consultar por LDAP casi todos los datos que BloodHound usa. Por eso el reconocimiento casi no se puede impedir: la defensa está en cortar caminos y en detectar, no en bloquear la lectura.

Para pasar tú la herramienta, en lectura:

- Método **DCOnly**: todo lo que es LDAP (grupos, confianzas, ACL, propiedades, OU, GPO, ADCS) hablando solo con un DC. No toca equipos miembro ni hace falta ser administrador en ellos.
- Métodos que **sí tocan equipos** (sesiones, grupos locales, `UserRights`, registro de CA y DC): necesitan acceso a esos equipos y algunos, administrador local. Para un inventario de permisos no hacen falta.
- La cuenta recolectora no necesita Domain Admin. Con permisos de lectura restringidos, basta meterla en un grupo de auditoría con *Read Property* y *Read Permissions* sobre los objetos.

`Get-ADGruposPrivilegiados`, `Get-ADDelegaciones` y `Get-ADPermisosDCSync` cubren a mano buena parte de lo mismo, sin instalar nada.

### Del borde a la corrección

Cada arista es un permiso o una relación que alguien puede abusar. Lee el destino: si llega a un objeto de Tier 0, es prioritario. Correcciones ya detalladas en [descriptores-acl](descriptores-acl.md) y [seguridad-tier0](seguridad-tier0.md).

| Borde de BloodHound | Qué permite | Cortar |
|---------------------|-------------|--------|
| `MemberOf` | Pertenencia a un grupo | Vaciar grupos privilegiados; nada anidado en Tier 0 |
| `ForceChangePassword` | Restablecer la contraseña de otro | Quitar el permiso de la OU o la cuenta |
| `AddMembers` | Meterse en un grupo | Revisar quién escribe `member` |
| `GenericAll`, `GenericWrite`, `WriteDacl`, `WriteOwner`, `Owns` | Control total o casi del objeto | Retirar la delegación; proteger con AdminSDHolder |
| `AddKeyCredentialLink` | Iniciar sesión sin la contraseña (shadow credentials) | Limpiar `msDS-KeyCredentialLink` y el permiso de escritura |
| `AllowedToDelegate`, `AllowedToAct` | Suplantar ante un servicio (delegación, RBCD) | Delegación restringida; cuota de equipos a 0; cuentas no delegables |
| `GetChanges` + `GetChangesAll` → `DCSync` | Replicar todas las contraseñas | Retirar el derecho de replicación de quien no sea DC |
| `GPLink`, `WriteGPLink`, `GPOLocalGroup` | Aplicar una GPO propia a una OU | Restringir editores y vínculos de GPO |
| `ADCSESC1` … `ESC14`, `GoldenCert`, `CoerceAndRelayNTLMtoADCS` | Suplantar con un certificado | [adcs-adfs-adlds](adcs-adfs-adlds.md); cerrar la coerción en [proteccion-credenciales](proteccion-credenciales.md) |
| `HasSession`, `AdminTo`, `CanRDP`, `CanPSRemote`, `ExecuteDCOM` | Moverse de un equipo a otro | Modelo de niveles; LAPS; limitar dónde se usa cada credencial |
| `DCFor`, `SyncLAPSPassword`, `ReadLAPSPassword`, `ReadGMSAPassword` | Leer secretos de un DC, de LAPS o de una gMSA | Revisar quién tiene ese derecho de lectura |
| `TrustedBy`, `SameForestTrust`, `CrossForestTrust`, `SpoofSIDHistory` | Cruzar una confianza | Filtrado de SID; autenticación selectiva |
| Aristas con prefijo `AZ` | Caminos en Entra y Azure | [entra-id](entra-id.md), [azure-rbac](azure-rbac.md) |

Flujo: elige los objetos de Tier 0 como destino, mira los caminos más cortos hacia ellos, corta el borde más cercano al origen y vuelve a recolectar para confirmar que el camino desapareció.

### Detectar al propio SharpHound

SharpHound lanza una serie de consultas LDAP contra el controlador de dominio para enumerar objetos de AD como nombres de equipo, grupos y cuentas de usuario. Señales: una sola cuenta que consulta casi todo el directorio por LDAP en poco tiempo; muchas conexiones a 445 por recolección de sesiones; lecturas del registro de los DC. Hace falta auditoría de LDAP o un rastro ETW y envío al SIEM: [auditoria-eventos](auditoria-eventos.md). Es ruidoso, pero solo se ve si el registro existe y llega.

## NetExec (antes CrackMapExec)

NetExec (nxc) evolucionó de CrackMapExec y lo usan profesionales de seguridad para enumeración y ejecución a través de protocolos como SMB, SSH, RDP, MSSQL, WinRM, FTP y LDAP. Los protocolos disponibles son smb, ssh, ldap, ftp, wmi, winrm, rdp, vnc, mssql y nfs.

En defensa interesa qué comprueba, porque cada comprobación corresponde a una condición que puedes cerrar y detectar. Lo que NetExec hace por LDAP y SMB coincide con varios scripts de esta skill; úsalos y no necesitas la herramienta.

| Lo que NetExec comprueba | Script equivalente | Qué cerrar | Cómo detectar |
|--------------------------|--------------------|-----------|---------------|
| Usuarios y grupos por LDAP anónimo o con cualquier cuenta | `Get-ADConfiguracionDominio` (Pre-Windows 2000) | Quitar el acceso anónimo; revisar el grupo compatible con versiones anteriores | Volumen de consultas LDAP de una cuenta |
| `--password-not-required`, `--admin-count` | `Get-ADCuentasRiesgo`, `Get-ADGruposPrivilegiados` | Quitar la marca; limpiar cuentas con `adminCount=1` | — |
| `--trusted-for-delegation` | `Get-ADCuentasRiesgo` | Delegación restringida; cuentas no delegables | 5136 sobre atributos de delegación |
| ASREProast (sin preautenticación) | `Get-ADCuentasRiesgo` | Exigir preautenticación Kerberos | 4768 con preautenticación 0 |
| Kerberoasting (usuarios con SPN) | `Get-ADSpnUsuarios` | gMSA y contraseñas largas | 4769 con cifrado RC4 |
| `--pass-pol` (política de contraseñas) | `Get-ADConfiguracionDominio`, `Export-IAMLineaBase` | Longitud, bloqueo y PSO correctos | — |
| `--shares` (recursos compartidos) | — (revisar en el servidor) | Quitar comparticiones abiertas y acceso de invitado | 5140, 5145 |
| SMB sin firma (`--gen-relay-list`) | `Test-ADProteccionCredenciales` | Exigir firma SMB en DC y servidores | Intentos de retransmisión NTLM |
| `--laps` (leer LAPS) | `Get-ADDelegaciones` | Revisar quién lee la contraseña de LAPS | 4662 sobre el atributo de LAPS |
| `--gmsa` (leer gMSA) | `Get-ADDelegaciones` | Revisar `PrincipalsAllowedToRetrieveManagedPassword` | — |
| `-M gpp_password` (cpassword en SYSVOL) | `Export-GPOAuditoria` | Borrar el XML y rotar la credencial | Lectura de SYSVOL |
| `--ntds`, `-M lsassy`, `--sam` (volcado de credenciales) | `Test-ADProteccionCredenciales` | LSA protegida, Credential Guard, niveles; copia del DC como Tier 0 | 10 de Sysmon sobre LSASS; 4624 tipo 3 |
| `-M zerologon`, `-M nopac`, `-M petitpotam`, `-M webdav` | `Test-ADSalud` (parches), `Test-ADProteccionCredenciales` (WebClient) | Mantener los DC parcheados; detener WebClient; firma | Fallos de Netlogon; coerción |

El rociado y la retransmisión de NetExec se cierran con lo de [proteccion-credenciales](proteccion-credenciales.md): umbral de bloqueo, firma SMB, menos NTLM y detección de muchos 4625 o 4771 desde un mismo origen.

### Detectar a NetExec

Autenticaciones del mismo origen contra muchos equipos en poco tiempo (4624 y 4625 tipo 3), lecturas de SYSVOL, acceso al recurso `ADMIN$` y, si ejecuta, servicios nuevos (7045) y 4697. Herramientas de detección ya escritas en [herramientas-comunidad](herramientas-comunidad.md).

## Impacket: mismo patrón, otro protocolo

[Impacket](https://github.com/fortra/impacket) es una colección de scripts en Python que hablan los mismos protocolos que `rpcclient`, `smbclient`/`smbmap` y `kerbrute` (SMB, RPC/SAMR, LDAP, Kerberos), así que casi todo lo que enumera ya está cubierto en otra fila de esta skill — solo cambia la herramienta, no la condición ni el rastro. No se duplica el detalle aquí; se indica a qué fila corresponde cada script.

| Script de Impacket | Qué hace | Corresponde a | Condición / rastro |
|---------------------|----------|----------------|---------------------|
| `GetNPUsers.py -usersfile ... -no-pass` | Enumera y extrae el hash AS-REP de cuentas sin preautenticación, **sin ninguna credencial**, dando una lista de usuarios | AS-REP Roasting (T1558.004) | Fila de [ataques-deteccion](ataques-deteccion.md#robo-de-credenciales): 4768 con tipo de preautenticación 0 |
| `GetUserSPNs.py` | Busca cuentas con SPN por LDAP (filtro `servicePrincipalName=*`) y pide sus tickets TGS para romperlos sin conexión | Kerberoasting (T1558.003) | Misma tabla: 4769 con cifrado `0x17`. **Siempre** autentica con una cuenta de dominio (contraseña, hash, clave AES o ticket): a diferencia de `GetNPUsers.py`, no tiene modo anónimo |
| `lookupsid.py` | RID cycling real: con sesión nula o cualquier credencial, traduce SID consecutivos (por defecto RID 0-3999, en lotes de 1000) a nombre, vía **LSAT** (`LsarLookupSids`), no SAMR | Enumeración de usuarios por RPC anónimo | Fila nueva de [ataques-deteccion](ataques-deteccion.md#reconocimiento-y-enumeración): igual que `rpcclient queryuser` ciclando RID a mano, o `enum4linux-ng -R` |
| `samrdump.py` | **No** cicla RID: enumera usuarios con una llamada directa `SamrEnumerateUsersInDomain` vía **SAMR**, igual que `rpcclient enumdomusers` o `enum4linux-ng -A` por defecto, y por cada uno consulta nombre completo, comentarios, grupo principal, contadores de inicio de sesión y vencimiento de contraseña | Enumeración de usuarios por RPC anónimo | Misma fila; requiere que la sesión (nula o con cualquier credencial) tenga acceso a `\pipe\samr` |
| `secretsdump.py` | Vuelca credenciales por DRSUAPI (DCSync), por SAM local o leyendo `ntds.dit` | DCSync (T1003.006) y copia de `Ntds.dit` (T1003.003) | Mismas filas de la tabla de robo de credenciales |
| `rpcdump.py` | Lista las interfaces RPC expuestas, sin credenciales | Igual que el escaneo de puertos | Fila de reconocimiento: picos de conexión a 135/445 |

## Kerbrute y PowerView

`kerbrute userenum` ya está documentado con su detección propia en [ataques-deteccion](ataques-deteccion.md#reconocimiento-y-enumeración) (4768 con `KDC_ERR_C_PRINCIPAL_UNKNOWN`, confirmado en su [README](https://github.com/ropnop/kerbrute)).

PowerView (parte de PowerSploit) enumera AD con cmdlets como `Get-DomainUser`, `Get-DomainGroupMember` o `Get-DomainTrust`. Usa las mismas consultas LDAP que BloodHound/SharpHound, así que comparte su misma limitación de detección: el reconocimiento LDAP casi no se puede bloquear, solo detectar por volumen (ver "Detectar al propio SharpHound" arriba). Lo que sí distingue a PowerView es el **nombre del cmdlet**: si el registro de bloques de script de PowerShell está activo (evento 4104), buscar los verbos `Get-Domain*`, `Get-Net*` y `Invoke-Kerberoast` revela su uso aunque la consulta LDAP de fondo sea indistinguible de un administrador legítimo con el módulo `ActiveDirectory`.

## SOAPHound: el mismo reconocimiento, sin pasar por LDAP

[SOAPHound](https://github.com/FalconForceTeam/SOAPHound) (FalconForce, GPLv3) recolecta para BloodHound los mismos datos que SharpHound, pero habla con el controlador de dominio por **ADWS** (Active Directory Web Services, TCP 9389) en vez de LDAP: envuelve las consultas en mensajes SOAP. El dato que trae es igual al de SharpHound o PowerView; lo que cambia es el protocolo, y por eso evita justo la detección por volumen de consultas LDAP de "Detectar al propio SharpHound" más arriba.

- **Puerto y proceso**: en los DC, cualquier conexión al puerto 9389 que no venga de `microsoft.activedirectory.webservices.exe` es la señal propia de SOAPHound. En un entorno típico, los clientes esperables de ADWS son `dsac.exe` (Centro de administración de Active Directory), el agente de Microsoft Monitoring Agent y PowerShell (módulo `ActiveDirectory`, que también usa ADWS).
- **Inyección en un proceso permitido**: si algo se inyecta en uno de esos procesos esperables y luego ese proceso abre una conexión a ADWS, es un intento de ocultarse dentro de un cliente de confianza.
- **Base de referencia por objetos**: cuántos objetos de AD consulta una cuenta frente a su uso habitual sirve igual por LDAP que por ADWS, pero exige una SACL personalizada y genera mucho volumen de registro.
- El registro de consultas LDAP del lado cliente en Defender for Endpoint apenas sirve contra ADWS, por sus límites diarios; Defender for Identity solo marca las consultas que ya considera sospechosas, y la mayoría de las de SOAPHound no lo son.

## Rubeus: abuso de Kerberos leído en defensa

[Rubeus](https://github.com/GhostPack/Rubeus) (GhostPack, BSD-3-Clause) pide y manipula tickets Kerberos en C#: Kerberoasting, AS-REP roasting, pass-the-ticket, overpass-the-hash y forja de tickets dorados o de plata cuando ya se tiene el hash de `krbtgt`.

- **Sin padre**: un 4769 (ticket de servicio) sin un 4768 (TGT) previo de la misma cuenta y equipo en ese controlador de dominio es la señal clásica de un ticket inyectado (pass-the-ticket) o forjado (golden/silver ticket). Un 4769 con grupos del PAC que no coinciden con la pertenencia real en AD apunta a lo mismo.
- **Kerberoasting**: muchos 4769 de una sola cuenta pidiendo tickets para SPN distintos en pocos minutos, sobre todo con tipo de cifrado `0x17` (RC4). AS-REP roasting es el mismo patrón pero en el 4768, sin preautenticación (`PreAuthType: 0`).
- **Ticket vivo más allá de su vida útil o con opciones atípicas**: comparar la vida del ticket contra la directiva de dominio, y el campo "Opciones de ticket" del 4769 contra lo habitual en ese entorno, separa a Rubeus del tráfico Kerberos normal.
- Por defecto Rubeus pide los tickets a través de `lsass.exe` como lo haría Windows, así que su tráfico aparece igual que el de un cliente legítimo; solo una solicitud en bruto a Kerberos desde un proceso que no sea `lsass.exe` (Sysmon evento 3, tráfico al puerto 88) delata una implementación propia del protocolo.

## Certipy: AD CS leído en defensa

[Certipy](https://github.com/ly4k/Certipy) (MIT) enumera plantillas y CA de AD CS por LDAP y RPC, y marca cuáles cumplen las condiciones ESC1 a ESC17; también puede pedir o forjar certificados cuando una es explotable. Su modo `find` es de solo lectura: lee, no cambia nada.

- La auditoría de la CA está **apagada por defecto**: sin activar la subcategoría "Servicios de certificados" y el filtro de auditoría de la CA (`certutil -setreg CA\AuditFilter 127`), los eventos 4886-4900 no se generan y Certipy pasa sin dejar rastro en el registro.
- **4886** (solicitud recibida) seguido de **4887** (certificado emitido) con un SAN o UPN que no coincide con la cuenta solicitante es la señal más fuerte de ESC1/ESC2/ESC6. Encadenado con un **4768** (TGT con PKINIT) de esa misma cuenta poco después, confirma que el certificado se usó para autenticar.
- **4885** o **4896** (cambio del filtro de auditoría, filas borradas de la base de la CA) es anti-forense: alguien cubrió sus huellas en la propia CA.
- Modificar una plantilla (ESC4) deja su propio rastro: evento **5136** sobre el objeto de la plantilla en AD, no en la CA.

## Shadow Credentials: Whisker y pyWhisker leídos en defensa

[Whisker](https://github.com/eladshamir/Whisker) (MIT, basado en código de DSInternals) y su versión en Python `pyWhisker` añaden una clave pública al atributo `msDS-KeyCredentialLink` de una cuenta: con eso, el atacante se autentica como esa cuenta por PKINIT sin tocar su contraseña ni su hash NTLM. Certipy también trae este abuso en su subcomando `shadow`.

- La detección exige una **SACL propia**: el evento **5136** (objeto de directorio modificado) solo se genera sobre este atributo si hay auditoría de "Cambios en el servicio de directorio" y una SACL que cubra `msDS-KeyCredentialLink` en el objeto; por defecto no la hay en objetos de usuario.
- Con esa SACL puesta, busca **5136** con `AttributeLDAPDisplayName` igual a `msDS-KeyCredentialLink` y `OperationType` de valor añadido, donde quien escribe no es la propia cuenta ni un proceso esperado (Entra Connect Sync, registro de dispositivos de AD FS o Windows Hello for Business).
- El uso posterior deja un **4768** con tipo de preautenticación 16 (PKINIT) en una cuenta que normalmente no se autentica así.
- Un inventario periódico de cuántas claves tiene cada cuenta en `msDS-KeyCredentialLink` (0 o 1 es lo normal) sirve de línea base aunque no haya SACL activa.

## LAPS: leer la contraseña local leído en defensa

Herramientas como `LAPSToolkit`, `pyLAPS` o `LAPSDumper` no hacen nada que una consulta LDAP normal no haga: leen el atributo donde LAPS guarda la contraseña del administrador local (`ms-Mcs-AdmPwd` en el LAPS heredado; `msLAPS-Password` o, si está cifrada, `msLAPS-EncryptedPassword` en Windows LAPS) y, de paso, enumeran qué cuentas tienen permiso de lectura sobre ese atributo en cada equipo. El riesgo no es la herramienta: es que el permiso de lectura esté mal delegado, porque leerlo con PowerShell puro (`Get-ADComputer -Properties ms-Mcs-AdmPwd`) deja el mismo rastro.

- El propio permiso ya es el hallazgo: antes de pensar en detección, revisa con `Get-ADDelegaciones` o `Find-LapsADExtendedRights` quién puede leer la contraseña de cada equipo. Un grupo amplio con ese derecho es una vulnerabilidad aunque nadie la haya usado todavía.
- La detección por registro **no viene activada por defecto**: hace falta SACL de auditoría sobre el atributo (`Set-AdmPwdAuditing` en el LAPS heredado, o auditoría de lectura equivalente en Windows LAPS) más la directiva "DS Access" en la GPO. Sin eso, ninguna lectura queda en el registro de seguridad.
- Con la SACL puesta, cada lectura exitosa del atributo genera uno o varios eventos **4662** ("se realizó una operación sobre un objeto") con el GUID del esquema que corresponde a `ms-Mcs-AdmPwd` o `msLAPS-Password` entre las propiedades accedidas; hay que traducir ese GUID una vez por bosque para poder filtrar por él. Varias lecturas de cuentas distintas sobre muchos equipos en poco tiempo, desde una cuenta que no es la del equipo de soporte ni una herramienta de bóveda, es el patrón de recolección masiva (el equivalente de `LAPSToolkit`/`pyLAPS` corriendo contra todo el dominio).
- En Windows LAPS, además del 4662 en el controlador de dominio, el propio ciclo de la contraseña queda en el canal de eventos dedicado `Microsoft-Windows-LAPS/Operational` del equipo gestionado (procesamiento 10003/10004, rotación con éxito 10018/10020); sirve para confirmar que la rotación ocurrió cuando se esperaba y no antes, lo que delataría un cambio forzado fuera de ciclo.
- Un script que busca `ms-Mcs-AdmPwd` o `msLAPS-Password` en un bloque de PowerShell (evento **4104** con ese texto) es otra señal, útil incluso sin SACL activa porque no depende de la auditoría del atributo, solo del registro de bloques de script.

## Scripts sueltos de foros, blogs y vídeos

Lo mismo que vale para cualquier script de la comunidad ([herramientas-comunidad](herramientas-comunidad.md)): antes de ejecutar uno, busca el repositorio original y su licencia, léelo entero (sobre todo `Set-`, `Remove-`, `Invoke-WebRequest` y texto en Base64), comprueba la fecha y pruébalo en laboratorio. Nunca `IEX (Invoke-WebRequest ...)`, aunque el README lo proponga. Un script que solo audita debería ser solo lectura: si pide escribir, pregunta por qué.

De los scripts defensivos útiles, esta skill ya trae versión propia y revisada: inventario, grupos privilegiados, cuentas en riesgo, delegaciones, DCSync, persistencia, ADCS y la línea base. Antes de copiar uno de fuera, mira si ya está cubierto.

## Fuentes

- [Bordes de BloodHound](https://bloodhound.specterops.io/resources/edges), [recolección de SharpHound](https://bloodhound.specterops.io/collect-data/ce-collection/sharphound-flags) y [permisos](https://bloodhound.specterops.io/collect-data/permissions)
- [Protocolos de NetExec](https://www.netexec.wiki/getting-started/selecting-and-using-a-protocol)
- Identificadores de técnicas y su detección: [ataques-deteccion](ataques-deteccion.md). Verifica los de MITRE en attack.mitre.org antes de citarlos.
- Detección de Rubeus (4768/4769 sin pareja, PAC con grupos que no coinciden): guías públicas de caza de Kerberoasting, pass-the-ticket y golden ticket sobre estos eventos, contrastadas con la documentación de Microsoft Learn de los propios eventos 4768, 4769 y 4771.
- Detección de Certipy y AD CS (4886-4900, filtro de auditoría apagado por defecto): guías de abuso de ESC1-ESC17 que citan estos eventos de la CA; confírmalos en el visor de eventos de una CA de prueba antes de construir una alerta.
- Detección de Shadow Credentials (5136 sobre `msDS-KeyCredentialLink`, necesidad de SACL propia): publicaciones sobre el ataque original de SpecterOps y guías de detección que insisten en que sin SACL el evento no se genera.
- Detección de lectura de LAPS (4662 sobre `ms-Mcs-AdmPwd`/`msLAPS-Password`, SACL no activa por defecto): guías de Microsoft y de la comunidad sobre auditoría de LAPS (`Set-AdmPwdAuditing`, traducción del GUID del esquema) y documentación de Microsoft Learn del canal `Microsoft-Windows-LAPS/Operational`.
