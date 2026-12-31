# Herramientas Sysinternals para Active Directory

Siete herramientas de Sysinternals cubren aspectos de AD que las herramientas
integradas del sistema no alcanzan con la misma facilidad: monitorizar llamadas
LDAP en tiempo real, comparar instantaneas del directorio, restaurar objetos
eliminados, auditar permisos de recursos compartidos, enumerar archivos abiertos
remotamente, listar canalizaciones con nombre y revisar sesiones de inicio de
sesion activas.

---

## AdInsight --- Monitorizacion LDAP en tiempo real

| Campo | Valor |
|---|---|
| Binario | `ADInsight.exe` (GUI) |
| Version | 1.2 |
| Requisitos | Windows Vista / Server 2008 en adelante |
| Mecanismo | Inyeccion de DLL (`ADInsightHook.dll`) en procesos que cargan `wldap32.dll` |
| Privilegio | Administrador local (para inyectar la DLL) |

### Para que sirve en defensa

- Depurar problemas de autenticacion y busqueda: se ve cada `ldap_bind`,
  `ldap_search_s`, `ldap_modify` con sus parametros reales.
- Detectar aplicaciones que realizan binds simples (contrasena en claro) en
  lugar de SASL/Kerberos.
- Correlacionar errores LDAP con fallos visibles en aplicaciones o scripts.
- Medir latencia de cada operacion contra un DC concreto.

### Consideraciones operativas

- La inyeccion de DLL puede activar alertas de EDR; notificar al equipo de
  seguridad antes de usar la herramienta.
- Solo captura trafico del equipo local; para ver llamadas desde otro servidor,
  ejecutar AdInsight en ese servidor.
- No modifica el directorio: es una herramienta de observacion.
- En entornos con Credential Guard habilitado la inyeccion puede fallar en
  algunos procesos protegidos.

### Ejemplo de uso defensivo

```text
1. Ejecutar ADInsight.exe como administrador en el servidor de aplicaciones.
2. Reproducir el problema (p.ej. un login fallido).
3. Filtrar por proceso o por codigo de error (p.ej. LDAP_INVALID_CREDENTIALS).
4. Revisar el DN del bind, el filtro de busqueda y la base utilizada.
```

---

## AD Explorer --- Navegacion, instantaneas y comparacion

| Campo | Valor |
|---|---|
| Binario | `ADExplorer.exe` (GUI) |
| Version | 1.52 |
| Requisitos | Windows Vista / Server 2008 en adelante |
| Funciones clave | Navegacion LDAP, edicion de atributos, instantaneas, comparacion de instantaneas |

### Para que sirve en defensa

- Explorar la estructura del directorio (OUs, objetos, atributos) sin
  necesidad de ADUC.
- Tomar instantaneas (`File > Create Snapshot`) del estado completo de AD en
  un momento dado.
- Comparar dos instantaneas (`File > Compare`) para detectar cambios:
  cuentas creadas, permisos modificados, atributos alterados.
- Buscar atributos concretos en todo el directorio (p.ej. encontrar todos
  los objetos con `adminCount=1`).

### Consideraciones operativas

- Las instantaneas pueden ocupar varios GB en dominios grandes; planificar
  espacio en disco.
- La comparacion entre instantaneas es intensiva en memoria; usar un equipo
  con al menos 8 GB de RAM libre.
- Permite edicion directa de atributos; en entornos de produccion usar modo
  de solo lectura (conectar con cuenta sin permisos de escritura).
- Las instantaneas son archivos binarios propietarios (`.dat`); no se pueden
  analizar con otras herramientas.

### Ejemplo de uso defensivo

```text
1. Tomar una instantanea antes de un cambio planificado (migracion, GPO nueva).
2. Ejecutar el cambio.
3. Tomar una segunda instantanea.
4. Comparar ambas para verificar que solo cambiaron los objetos esperados.
```

### Linea base periodica

Programar la captura semanal de instantaneas (`ADExplorer.exe -snapshot "" salida.dat`)
y almacenarlas con fecha. En caso de incidente, comparar la ultima instantanea
limpia con el estado actual para identificar persistencia (cuentas creadas,
SPNs agregados, ACLs modificadas).

---

## AdRestore --- Restauracion de objetos eliminados (tombstone)

| Campo | Valor |
|---|---|
| Binario | `adrestore.exe` (CLI) |
| Version | 1.2 |
| Requisitos | Windows Server 2000 en adelante |
| Privilegio | Administrador de dominio o permiso delegado sobre el contenedor `Deleted Objects` |

### Para que sirve en defensa

- Listar objetos eliminados que aun estan en el periodo de tombstone
  (por defecto 180 dias).
- Restaurar objetos eliminados accidentalmente (cuentas de usuario, grupos,
  OUs) sin necesidad de restaurar desde backup.
- Verificar si un atacante elimino cuentas o grupos como parte de un ataque
  destructivo.

### Sintaxis

```text
adrestore            # Lista todos los objetos eliminados
adrestore -r         # Restaura interactivamente (pregunta por cada objeto)
adrestore -r "nombre"  # Restaura objetos cuyo nombre contenga la cadena
```

### Consideraciones operativas

- Los objetos restaurados pierden la mayoria de sus atributos (grupo,
  pertenencia a grupos, permisos); solo se conserva el DN y algunos
  atributos basicos. Para restauracion completa usar la Papelera de
  reciclaje de AD (requiere nivel funcional Windows Server 2008 R2+).
- No funciona con la Papelera de reciclaje de AD habilitada (los objetos
  ya no aparecen como tombstones clasicos).
- El periodo de tombstone se configura en `CN=Directory Service,CN=Windows NT,
  CN=Services,CN=Configuration,DC=...` atributo `tombstoneLifetime`.
- Referencia tecnica: KB 840001.

---

## ShareEnum --- Auditoria de permisos en recursos compartidos

| Campo | Valor |
|---|---|
| Binario | `ShareEnum.exe` (GUI) |
| Version | 1.61 |
| Requisitos | Windows Vista / Server 2008 en adelante |
| Mecanismo | NetBIOS enumeration + `WNetEnumResource` + `NetShareEnum` |
| Privilegio | Administrador de dominio para visibilidad completa |

### Para que sirve en defensa

- Escanear todos los recursos compartidos (archivos e impresoras) accesibles
  en el dominio y mostrar su configuracion de seguridad.
- Detectar recursos compartidos abiertos a `Everyone` o `Authenticated Users`
  sin restriccion.
- Identificar carpetas compartidas ocultas (terminadas en `$`) con permisos
  excesivos.
- Inventariar la superficie de ataque de movimiento lateral basado en
  archivos compartidos.

### Consideraciones operativas

- El escaneo genera trafico significativo de enumeracion NetBIOS y SMB;
  ejecutar fuera de horario de produccion o limitar el alcance a OUs
  especificas.
- Requiere que el servicio `Server` (LanmanServer) este activo en los
  equipos destino.
- No modifica permisos; es una herramienta de solo lectura.
- Complementa la auditoria de descriptores de seguridad documentada en
  `descriptores-acl.md`.

### Ejemplo de uso defensivo

```text
1. Ejecutar ShareEnum.exe como administrador de dominio.
2. Esperar a que complete el escaneo del dominio.
3. Ordenar resultados por la columna de permisos.
4. Identificar recursos con ACE para Everyone, Authenticated Users o
   Domain Users con permisos de escritura.
5. Documentar hallazgos y coordinar remediacion con los propietarios.
```

---

## PsFile --- Archivos abiertos remotamente

| Campo | Valor |
|---|---|
| Binario | `psfile.exe` (CLI, PsTools) |
| Requisitos | Privilegio administrativo en el equipo remoto |
| Mecanismo | NET API (`NetFileEnum`, `NetFileClose`) |

### Para que sirve en defensa

- Listar archivos abiertos en un servidor de archivos por conexiones remotas,
  util durante la respuesta a incidentes para detectar acceso no autorizado.
- Identificar sesiones que mantienen archivos criticos abiertos (NTDS.dit,
  archivos de base de datos, documentos confidenciales).
- Cerrar archivos abiertos por sesiones sospechosas (con parametro `-c`).

### Sintaxis

```text
psfile \\Servidor                    # Lista archivos abiertos remotamente
psfile \\Servidor -u Admin -p Pass   # Con credenciales explicitas
psfile \\Servidor ruta               # Filtra por ruta
psfile \\Servidor Id -c              # Cierra el archivo con ese Id
```

### Consideraciones operativas

- El cierre de archivos (`-c`) puede causar perdida de datos en aplicaciones
  que no guardan periodicamente; usar solo en respuesta a incidentes
  confirmados.
- Complementa los eventos de auditoria de acceso a objetos (Event ID 4663).
- En servidores con alto volumen de archivos abiertos, filtrar por ruta
  para reducir la salida.

---

## PipeList --- Enumeracion de canalizaciones con nombre

| Campo | Valor |
|---|---|
| Binario | `pipelist.exe` (CLI) |
| Version | 1.03 |
| Requisitos | Windows 11 / Server 2019 en adelante |
| Mecanismo | `NtQueryDirectoryFile` (API no documentada) |

### Para que sirve en defensa

- Enumerar todas las canalizaciones con nombre (named pipes) activas en un
  sistema, mostrando instancias maximas y activas.
- Detectar canalizaciones sospechosas creadas por herramientas ofensivas
  (Cobalt Strike, PsExec, Metasploit crean pipes con nombres
  caracteristicos).
- Validar que las canalizaciones esperadas del sistema (p.ej. `\lsass`,
  `\epmapper`, `\spoolss`) estan presentes y sin anomalias.

### Consideraciones operativas

- La herramienta es de solo lectura; no cierra ni modifica canalizaciones.
- Algunos nombres de pipe son efimeros y pueden desaparecer entre
  ejecuciones sucesivas.
- Complementa el monitoreo con Sysmon Event ID 17 (Pipe Created) y
  18 (Pipe Connected).
- Utiles como indicador de compromiso: comparar la lista de pipes con
  una linea base conocida.

### Ejemplo de uso defensivo

```text
1. Capturar linea base de pipes en servidores criticos:
   pipelist.exe > C:\Baselines\pipes_%COMPUTERNAME%.txt
2. Programar ejecucion periodica via tarea programada.
3. Comparar con la linea base usando fc o diff.
4. Investigar pipes no reconocidas (especialmente las que aceptan
   multiples instancias).
```

---

## LogonSessions --- Sesiones de inicio de sesion activas

| Campo | Valor |
|---|---|
| Binario | `logonsessions.exe` (CLI) |
| Version | 1.41 |
| Requisitos | Windows Vista / Server 2008 en adelante |
| Privilegio | Administrador local |

### Para que sirve en defensa

- Enumerar todas las sesiones de inicio de sesion activas en un equipo,
  incluyendo tipo de autenticacion (Kerberos, NTLM, Negotiate), tipo de
  logon (Interactive, RemoteInteractive, Network, Service) y SID.
- Detectar sesiones de red inesperadas que podrian indicar movimiento lateral.
- Identificar sesiones con paquete de autenticacion NTLM en entornos que
  deberian usar exclusivamente Kerberos.
- Con `-p`, listar los procesos asociados a cada sesion para correlacionar
  actividad sospechosa.

### Sintaxis

```text
logonsessions          # Lista sesiones activas
logonsessions -p       # Incluye procesos por sesion
logonsessions -c       # Salida en formato CSV
logonsessions -ct      # Salida en formato TSV
```

### Campos de salida

| Campo | Descripcion |
|---|---|
| Logon session | Identificador LUID de la sesion |
| User name | Cuenta que inicio la sesion |
| Auth package | Paquete de autenticacion (Kerberos, NTLM, Negotiate, MICROSOFT_AUTHENTICATION_PACKAGE_V1_0) |
| Logon type | Tipo de inicio de sesion (Interactive, RemoteInteractive, Network, Service, Batch, NetworkCleartext) |
| Session | Numero de sesion de Terminal Services |
| Sid | SID de la cuenta |
| Logon time | Marca de tiempo del inicio de sesion |
| DNS Domain | Dominio DNS de la cuenta |
| UPN | Nombre principal de usuario |

### Consideraciones operativas

- Las sesiones de tipo `Network` son las mas comunes en servidores de
  archivos y no persisten credenciales en memoria (salvo con
  `NetworkCleartext`).
- Sesiones `RemoteInteractive` corresponden a RDP; en Tier 0 solo
  deberian aparecer desde estaciones de administracion (PAW).
- Comparar con `quser` y `query session` para correlacionar sesiones
  de Terminal Services.
- Complementa los scripts `Get-ADCuentasRiesgo.ps1` y
  `Test-ADProteccionCredenciales.ps1` del skill.

### Ejemplo de uso defensivo

```text
1. En un DC, ejecutar: logonsessions -p > sesiones.txt
2. Buscar sesiones con Auth package = NTLM (deberian ser minimas en Tier 0).
3. Buscar sesiones RemoteInteractive desde equipos que no son PAW.
4. Revisar procesos asociados a sesiones sospechosas con -p.
```

---

## Relacion con otros recursos del skill

| Herramienta | Referencia relacionada | Conexion |
|---|---|---|
| AdInsight | `troubleshooting.md` | Depuracion de problemas LDAP y autenticacion |
| AD Explorer | `auditoria-eventos.md`, `ataques-deteccion.md` | Instantaneas para deteccion de cambios no autorizados |
| AdRestore | `backup-recuperacion.md` | Restauracion de objetos eliminados como alternativa a backup |
| ShareEnum | `descriptores-acl.md` | Auditoria de permisos en recursos compartidos de red |
| PsFile | `respuesta-incidentes.md` | Deteccion de acceso no autorizado a archivos durante incidentes |
| PipeList | `ataques-deteccion.md`, `herramientas-defensa.md` | Deteccion de canalizaciones creadas por herramientas ofensivas |
| LogonSessions | `proteccion-credenciales.md`, `seguridad-tier0.md` | Auditoria de sesiones y paquetes de autenticacion en Tier 0 |

---

## Fuentes

- <https://learn.microsoft.com/es-es/sysinternals/downloads/adinsight>
- <https://learn.microsoft.com/es-es/sysinternals/downloads/adexplorer>
- <https://learn.microsoft.com/es-es/sysinternals/downloads/adrestore>
- <https://learn.microsoft.com/es-es/sysinternals/downloads/shareenum>
- <https://learn.microsoft.com/es-es/sysinternals/downloads/psfile>
- <https://learn.microsoft.com/es-es/sysinternals/downloads/pipelist>
- <https://learn.microsoft.com/es-es/sysinternals/downloads/logonsessions>
