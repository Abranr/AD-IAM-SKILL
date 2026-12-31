# Auditoria de hardening de Active Directory

Referencia del script **Invoke-ADHardeningAudit.ps1** (v1.0.0, autor Juan Caicedo, licencia MIT).  
Proyecto: <https://github.com/juanmanuelcaicedo/AD-Hardening-Audit>

## Proposito

Auditoria de **solo lectura** que recolecta la configuracion de dominio, cuentas privilegiadas, usuarios, equipos, politicas de contrasena, delegaciones, GPOs, SYSVOL y configuracion de los DCs.  
No modifica ningun objeto ni configuracion.

### Salida generada

| Archivo | Contenido |
|---------|-----------|
| `Resumen.html` | Informe ejecutivo autonomo (puntaje de riesgo, graficos SVG, tendencia entre auditorias, prioridades, hoja de ruta, anexo tecnico). Sin conexion a Internet. |
| `Hallazgos.csv` | Hallazgos priorizados por severidad |
| CSV por hallazgo | Objetos afectados de cada hallazgo individual |
| Inventarios | Usuarios, equipos, DCs y GPOs |

### Parametros

| Parametro | Tipo | Descripcion |
|-----------|------|-------------|
| `-OutputPath` | string | Carpeta de salida (por defecto `AD-Audit-yyyyMMdd-HHmm` en la ubicacion actual) |
| `-InactiveDays` | int | Dias de inactividad para marcar cuentas (por defecto 90) |
| `-SkipDCChecks` | switch | Omitir comprobaciones remotas de los DCs (registro, servicios, parches) |
| `-Demo` | switch | Genera un `Resumen.html` de ejemplo con 24 hallazgos simulados, sin consultar AD |
| `-HistorialPath` | string | Archivo JSON donde se acumula el puntaje de cada corrida (por defecto, junto a la carpeta de auditorías) para dibujar la tendencia entre auditorías sucesivas |

### Requisitos

- Modulos RSAT: `ActiveDirectory` y `GroupPolicy`.
- Ejecutar desde un equipo de administracion (no es necesario en un DC).
- Cuenta con lectura completa del dominio.
- Las comprobaciones remotas de DCs requieren WinRM y permisos de administrador local; se omiten con `-SkipDCChecks`.

---

## Fases de auditoria

El script ejecuta ocho fases secuenciales. Cada hallazgo se registra con `Add-Finding`, que almacena titulo, descripcion, severidad, categoria, ID de MITRE ATT&CK, recomendacion y datos CSV opcionales.

### 1. Dominio y bosque

Recolecta informacion de bosque y dominio, niveles funcionales, tiempo de vida del tombstone, estado del AD Recycle Bin y enumeracion de trusts. Mapea la version del esquema a la version de Windows Server correspondiente. Evalua politicas de contrasena finas (Fine-Grained Password Policies) y la politica de contrasena predeterminada del dominio.

| Comprobacion | Severidad | MITRE |
|--------------|-----------|-------|
| Complejidad deshabilitada | Alta | - |
| Longitud minima < 14 caracteres | Media | - |
| Edad maxima > 365 dias | Baja | - |
| Umbral de bloqueo no configurado | Media | - |
| Cifrado reversible habilitado | Critica | - |

### 2. Contrasenas

| Comprobacion | Severidad | MITRE |
|--------------|-----------|-------|
| krbtgt sin rotacion > 180 dias | Critica | T1558.001 |
| RC4 en uso (AES no forzado) | Alta | T1558.003 |
| Cuentas con cifrado DES | Alta | T1558.004 |
| PreAuth deshabilitada (AS-REP Roastable) | Alta | T1558.004 |

### 3. Usuarios

Genera inventario completo de usuarios con atributos detallados. Evalua:

| Comprobacion | Severidad | MITRE |
|--------------|-----------|-------|
| Usuarios inactivos | Media | T1136.002 / T1087.002 |
| PwdNeverExpires | Media | T1110 |
| Huerfanos de AdminCount | Baja | - |
| Usuarios con SIDHistory | Alta | T1134.005 |
| Contrasenas en campo Description | Alta | T1552 |
| Cuenta Guest habilitada | Media | T1078.001 |
| Contrasena antigua del Administrador integrado | Media | T1078.002 |

### 4. Grupos privilegiados

Enumera grupos privilegiados por SID (no por nombre, para compatibilidad con cualquier idioma):

| Grupo | SID |
|-------|-----|
| Domain Admins | S-1-5-21-*-512 |
| Enterprise Admins | S-1-5-21-*-519 |
| Schema Admins | S-1-5-21-*-518 |
| Administrators | S-1-5-32-544 |
| Account Operators | S-1-5-32-548 |
| Server Operators | S-1-5-32-549 |
| Print Operators | S-1-5-32-550 |
| Backup Operators | S-1-5-32-551 |
| Group Policy Creator Owners | S-1-5-21-*-520 |
| Key Admins | por nombre |
| Enterprise Key Admins | por nombre |
| DnsAdmins | por nombre |

| Comprobacion | Severidad | MITRE |
|--------------|-----------|-------|
| Domain Admins > 5 miembros | Alta | T1078.002 |
| Enterprise/Schema Admins con miembros permanentes | Alta | T1078.002 |
| Grupos de operadores con miembros | Media | - |
| DnsAdmins con miembros (escalacion a SYSTEM) | Alta | - |
| Cuentas privilegiadas con SPN (Kerberoastable) | Critica | T1558.003 |
| Privilegiados con PwdNeverExpires | Alta | - |
| Privilegiados inactivos | Alta | - |
| Privilegiados fuera de Protected Users y sin marca de sensibilidad | Alta | T1550 / T1558 |
| Huerfanos con adminCount=1 | Baja | - |

### 5. Equipos

Inventario de equipos con deteccion de atributos LAPS (legacy `ms-Mcs-AdmPwdExpirationTime` y Windows LAPS `msLAPS-PasswordExpirationTime`) y RBCD (`msDS-AllowedToActOnBehalfOfOtherIdentity`).

| Comprobacion | Severidad | MITRE |
|--------------|-----------|-------|
| Equipos inactivos | Media | - |
| Sistemas operativos obsoletos (XP, Vista, 7, 8, Server 2000-2012) | Alta | T1190 / T1210 |
| Windows 10 proximo a EoL | Baja | - |
| Delegacion sin restriccion en equipos no-DC | Critica | T1558 / T1187 |
| RBCD configurado | Media | T1134 |
| Contrasena de maquina > 60 dias | Media | - |
| Esquema LAPS ausente | Alta | - |
| Cobertura LAPS por equipo | Media | T1550.002 |
| Grupos vacios | Baja | - |

### 6. GPOs y SYSVOL

Inventario de GPOs con parsing de reportes XML y exportacion de reportes HTML completos.

| Comprobacion | Severidad | MITRE |
|--------------|-----------|-------|
| GPOs sin vincular | Baja | - |
| GPOs con toda la configuracion deshabilitada | Baja | - |
| cpassword en archivos XML de GPP (MS14-025) | Critica | T1552.006 |
| Scripts en SYSVOL con credenciales potenciales | Alta | T1552.001 |

### 7. Configuracion de los DCs

Mediante `Invoke-Command` (requiere WinRM), examina cada DC:

| Comprobacion | Severidad | MITRE |
|--------------|-----------|-------|
| SMB1 habilitado | Alta | T1210 |
| Firma SMB no requerida | Alta | T1557 |
| Firma LDAP no requerida | Alta | T1557 |
| LDAP channel binding no forzado | Alta | T1557 |
| LmCompatibilityLevel < 5 (permite NTLMv1) | Alta | T1557.001 |
| RunAsPPL no habilitado | Alta | T1003.001 |
| Print Spooler en ejecucion | Alta | T1187 / CVE-2021-34527 |
| DCs sin parches > 60 dias | Alta | T1210 |

Incluye resumen de replicacion via `repadmin /replsummary`.

### 8. Generacion del resumen

Ordena hallazgos por severidad, exporta `Hallazgos.csv`, calcula estadisticas y metricas, e invoca `New-ADExecutiveReport` para generar el informe HTML.

---

## Clasificacion de severidad

| Severidad | Peso (scoring) | Significado |
|-----------|----------------|-------------|
| Critica | 20 | Riesgo de compromiso inmediato del dominio |
| Alta | 8 | Debilidad explotable con impacto significativo |
| Media | 3 | Configuracion suboptima con riesgo moderado |
| Baja | 1 | Mejora recomendada, bajo impacto inmediato |
| Info | 0 | Informativo, sin impacto en el puntaje |

### Formula de puntaje de riesgo

```
raw = SUM(cantidad_por_severidad * peso)
score = 100 * (1 - exp(-raw / 60))
```

Escala de saturacion exponencial: acumula rapido con los primeros hallazgos criticos y se satura al acercarse a 100. Esto evita que un dominio con muchos hallazgos informativos infle artificialmente el puntaje.

---

## Informe ejecutivo HTML

El informe `Resumen.html` es completamente autonomo (sin dependencias externas) e incluye:

### Visualizaciones SVG

- **Gauge de riesgo**: arco SVG animado con colores por zona (verde < 30, amarillo 30-60, naranja 60-80, rojo > 80).
- **Donut chart**: distribucion de hallazgos por severidad con leyenda y porcentajes.
- **Barras apiladas por categoria**: las 12 categorias con desglose de severidades.
- **Medidores de higiene**: barras de progreso con objetivo del 95% para metricas clave (cuentas activas con contrasena vigente, equipos con LAPS, privilegiados en Protected Users, etc.).
- **Tendencia entre auditorias**: grafico de linea con area (SVG) del puntaje de riesgo a lo largo de hasta 12 corridas, mas indicadores de variacion (&uarr;/&darr;) para el puntaje y los hallazgos criticos/altos, y barras comparativas por severidad (auditoria anterior vs. actual). Se alimenta de un archivo `HistorialPath` (JSON) que el propio script actualiza en cada corrida; si es la primera vez, la seccion lo indica y no dibuja el grafico.

### CSS del informe

Aproximadamente 170 lineas con:
- Diseno responsivo con breakpoints para movil y escritorio.
- Estilos de impresion (`@media print`).
- Soporte para `prefers-reduced-motion` (desactiva animaciones).
- Variables CSS para colores de severidad.

### JavaScript del informe

Aproximadamente 80 lineas con:
- Filtrado por severidad (botones toggle).
- Busqueda de texto libre en hallazgos.
- Expandir/colapsar secciones del anexo tecnico.

### Acordeones (`<details>`, sin JavaScript adicional)

- Cada hallazgo del anexo tecnico (control nativo del navegador).
- "&iquest;Como se calcula el puntaje?" en la seccion de tendencia.
- El resto de los hallazgos de cada fase de la hoja de ruta (se muestran 3 y el resto queda plegado). En impresion se fuerzan visibles aunque no se hayan abierto.

### Hoja de ruta de remediacion

El informe genera automaticamente una hoja de ruta en cuatro fases:

| Fase | Plazo | Enfoque |
|------|-------|---------|
| Inmediato | 0-7 dias | Hallazgos criticos (cpassword, krbtgt, delegacion sin restriccion) |
| Corto plazo | 30 dias | Hallazgos altos (RC4, SMB, LDAP, privilegios excesivos) |
| Medio plazo | 90 dias | Hallazgos medios (politicas de contrasena, cuentas inactivas, LAPS) |
| Mejora continua | 6 meses | Hallazgos bajos e informativos, automatizacion de auditorias periodicas |

---

## Modo Demo

Con el parametro `-Demo`, el script genera un informe de ejemplo con 24 hallazgos realistas sembrados con `New-Object System.Random 42` (semilla fija para reproducibilidad). Util para:

- Presentar la herramienta a gerencia antes de ejecutarla en produccion.
- Verificar que el informe se renderiza correctamente.
- Entrenar al equipo en la interpretacion del informe.

---

## Funciones auxiliares clave

| Funcion | Proposito |
|---------|-----------|
| `Add-Finding` | Registra un hallazgo con titulo, descripcion, severidad, categoria, MITRE ID, recomendacion y datos CSV |
| `Test-SchemaAttr` | Verifica existencia de atributos de esquema (LAPS, RBCD) |
| `New-ADExecutiveReport` | Genera el informe HTML completo con todas las visualizaciones |
| `ConvertTo-HtmlText` | Corrige entidades HTML para caracteres acentuados en espanol |
| `Format-Cell` | Maneja datetime, booleanos y arrays para tablas HTML |

---

## Mapeo MITRE ATT&CK

El script referencia las siguientes tecnicas:

| Tecnica | Descripcion | Fase |
|---------|-------------|------|
| T1003.001 | LSASS Memory (credential dumping) | DCs |
| T1078.001 | Default Accounts (Guest) | Usuarios |
| T1078.002 | Domain Accounts (privilegios excesivos) | Usuarios, Grupos |
| T1087.002 | Domain Account Discovery | Usuarios |
| T1110 | Brute Force (PwdNeverExpires) | Usuarios |
| T1134 | Access Token Manipulation (RBCD) | Equipos |
| T1134.005 | SID-History Injection | Usuarios |
| T1136.002 | Domain Account Creation (inactivos) | Usuarios |
| T1187 | Forced Authentication (Spooler, delegacion) | DCs, Equipos |
| T1190 | Exploit Public-Facing Application (OS obsoleto) | Equipos |
| T1210 | Exploitation of Remote Services (SMB1, parches) | Equipos, DCs |
| T1550 | Use Alternate Authentication Material | Grupos |
| T1550.002 | Pass the Hash (sin LAPS) | Equipos |
| T1552 | Unsecured Credentials (Description) | Usuarios |
| T1552.001 | Credentials in Files (SYSVOL scripts) | GPOs |
| T1552.006 | Group Policy Preferences (cpassword) | GPOs |
| T1557 | Adversary-in-the-Middle (SMB/LDAP signing) | DCs |
| T1557.001 | LLMNR/NBT-NS (NTLMv1) | DCs |
| T1558 | Steal or Forge Kerberos Tickets | Equipos, Grupos |
| T1558.001 | Golden Ticket (krbtgt) | Contrasenas |
| T1558.003 | Kerberoasting (RC4, SPN en privilegiados) | Contrasenas, Grupos |
| T1558.004 | AS-REP Roasting (DES, PreAuth) | Contrasenas |

---

## Integracion con el skill

El script se encuentra en `sample_codes/common-patterns/Invoke-ADHardeningAudit.ps1`.  
Es complementario a los scripts de inventario existentes (`Get-ADCuentasRiesgo`, `Get-ADGruposPrivilegiados`, `Get-ADKerberosRC4`, etc.) y ofrece una vista consolidada con puntaje de riesgo e informe ejecutivo.

### Ejemplo de uso

```powershell
# Auditoria completa
.\Invoke-ADHardeningAudit.ps1 -OutputPath C:\Auditoria

# Omitir comprobaciones remotas de DCs
.\Invoke-ADHardeningAudit.ps1 -SkipDCChecks

# Modo demo para presentacion
.\Invoke-ADHardeningAudit.ps1 -Demo

# Personalizar dias de inactividad
.\Invoke-ADHardeningAudit.ps1 -InactiveDays 120
```

## Fuentes

- Juan Caicedo, *AD Hardening Audit* v1.0.0 — <https://github.com/juanmanuelcaicedo/AD-Hardening-Audit>
- MITRE ATT&CK — <https://attack.mitre.org/>
- Microsoft, *Active Directory Security Best Practices* — <https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/plan/security-best-practices/best-practices-for-securing-active-directory>
