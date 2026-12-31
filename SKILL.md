---
name: microsoft-active-directory
description: 'Administra, diseña, audita, endurece y remedia identidades en Microsoft Active Directory y Entra ID con documentación oficial de Microsoft. Cubre AD DS (DC, FSMO, replicación, DNS, GPO, confianzas), Kerberos, NTLM, LDAP, gMSA, LAPS, Tier 0, AD CS, AD FS, Entra Connect, Azure RBAC, B2B, Hello, y la función IAM completa: arquitectura, estándares de autenticación, autorización, sesiones y privilegios, evaluación de integraciones, SSO, MFA, acceso condicional, IGA, SCIM, conectores y agentes, altas y bajas, PIM, PAM, mínimo privilegio, línea base, cambios, vulnerabilidades, remediación y respuesta a incidentes. También migración, recuperación del bosque y estudio de Learn o SC-300. Actívala con "Active Directory", "AD", "directorio activo", "GPO", "repadmin", "krbtgt", "Domain Admins", "hardening AD", "IAM", "IGA", "PAM", "SSO", "MFA", "Entra ID", "Azure AD", o al escribir PowerShell de ActiveDirectory o Graph, aunque no se nombre la skill. Enfoque defensivo, no de explotación.'
---

# Microsoft Active Directory e IAM

Active Directory es la plataforma de identidad local de Windows Server: AD DS (directorio y autenticación), AD CS (PKI), AD FS (federación), AD LDS (LDAP ligero) y su unión con Microsoft Entra ID. Sobre esa base cubre las funciones de un puesto de Gestión de Identidades y Accesos: diseñar, definir estándares, integrar, automatizar, operar, proteger y remediar. Esta skill guarda lo estable y frecuente; lo que cambia se consulta en Microsoft Learn.

## Reglas de trabajo

1. **Solo lectura por defecto.** Empieza con `Get-*`, `repadmin /show*`, `dcdiag` o informes. Antes de proponer un cambio indica alcance, impacto, reversión y cómo verificarlo. No ejecutes cambios sin aprobación explícita del usuario para ese cambio; antes, pasa la compuerta de [operacion-plataformas.md](references/operacion-plataformas.md) y muestra el resultado de `-WhatIf`.
2. **Nunca presentes como rutina** lo que es irreversible o afecta a todo el bosque: extender el esquema, subir niveles funcionales, habilitar la papelera de reciclaje, tomar (seize) FSMO, restauración autoritativa, restablecer krbtgt, `Reset-ComputerMachinePassword` en un DC.
3. **Usa SID, no nombres, para los grupos integrados.** En servidores en español "Domain Admins" es "Admins. del dominio". Tabla de RID en [seguridad-tier0.md](references/seguridad-tier0.md). Con `auditpol` usa GUID de subcategoría por la misma razón.
4. **Verifica lo que cambia** (fechas de aplicación, versiones mínimas, valores predeterminados, KB) en Learn antes de afirmarlo. Lo local se verificó el 2026-12-22.
5. **No muestres secretos.** Si un script encuentra contraseñas (descripciones, `cpassword`, LAPS), informa del objeto o la ruta, no del valor.
6. **Pregunta solo lo que cambia la respuesta**: versión de SO de los DC, nivel funcional, uno o varios dominios, híbrido o no.
7. **Entrega el producto, no la explicación.** Si piden un estándar, una evaluación, un plan o un registro, complétalo con las plantillas de `assets/` y marca como supuesto lo que no conste.
8. **Herramientas externas**: recomiéndalas desde [herramientas-comunidad.md](references/herramientas-comunidad.md) con sus precauciones; no las descargues ni ejecutes sin autorización.
9. **No finjas acceso.** Ejecutar requiere conexión y permisos en el entorno; sin ellos, entrega los comandos y pide la salida. Para productos que no son de Microsoft, consulta la documentación del fabricante.

## Conceptos clave

- **Lógico**: bosque (límite de seguridad, esquema y catálogo global comunes) > árbol > dominio (límite de replicación y administración) > OU (delegación y GPO). El dominio **no** es un límite de seguridad; el bosque sí.
- **Físico**: DC (NTDS.dit + SYSVOL), GC, RODC, sitios, subredes y vínculos de sitio.
- **Replicación**: multimaestro, salvo 5 roles FSMO (esquema y nombres de dominio por bosque; RID, PDC e infraestructura por dominio).
- **Autenticación**: Kerberos (depende de DNS, hora y SPN) y NTLM (heredado, a eliminar).
- **Tier 0**: DC, AD CS, AD FS, Entra Connect o Cloud Sync, y todo lo que los administra, respalda o virtualiza. Comprometer uno equivale a comprometer el dominio.

## A dónde ir

Si la petición viene por función del puesto IAM, empieza por [funciones-iam.md](references/funciones-iam.md): relaciona las 14 funciones con su referencia, script y entregable.

### Función IAM

| Tarea | Referencia |
|-------|------------|
| Arquitectura IAM; evaluar e integrar aplicaciones; OIDC, SAML, SCIM | [iam-arquitectura.md](references/iam-arquitectura.md) |
| Estándares de autenticación, autorización, sesiones y privilegios; política a control | [iam-estandares.md](references/iam-estandares.md) |
| IGA, conectores, agentes, API, altas, cambios y bajas, separación de funciones | [iga-automatizacion.md](references/iga-automatizacion.md) |
| Mínimo privilegio, privilegio temporal, coordinación con PAM | [minimo-privilegio-pam.md](references/minimo-privilegio-pam.md) |
| Línea base, desviaciones, control de cambios, actualizaciones, mantenimiento | [operacion-plataformas.md](references/operacion-plataformas.md) |
| Vulnerabilidades de identidad: prioridad, corrección y reversión | [remediacion.md](references/remediacion.md) |
| Lista de controles para auditar AD, DC, GPO y Entra; `dSHeuristics` | [controles-auditoria.md](references/controles-auditoria.md) |
| Indicios de compromiso, contención, proteger el tenant si cae AD, códigos de error y KQL | [respuesta-incidentes.md](references/respuesta-incidentes.md) |
| Directivas de acceso condicional por persona, código de dispositivo | [acceso-condicional-catalogo.md](references/acceso-condicional-catalogo.md) |
| Retirada de SMS y voz, passkeys por perfil, primera credencial y recuperación | [metodos-autenticacion.md](references/metodos-autenticacion.md) |
| Registro de aplicaciones, permisos y consentimiento, SSO con SAML, certificados, errores AADSTS | [aplicaciones-sso.md](references/aplicaciones-sso.md) |
| Invitados, acceso entre organizaciones, restricciones de tenant | [identidades-externas.md](references/identidades-externas.md) |
| Azure RBAC, acceso elevado, identidades administradas, roles para cargas de IA | [azure-rbac.md](references/azure-rbac.md) |
| Detecciones de ID Protection, conservación y exportación de registros, alertas | [supervision-riesgo.md](references/supervision-riesgo.md) |
| Mapa de ataques a AD: condición, rastro, cierre e identificador ATT&CK; validar hallazgos | [ataques-deteccion.md](references/ataques-deteccion.md) |
| BloodHound, NetExec, Impacket, kerbrute, PowerView, SOAPHound, Rubeus, Certipy, Whisker y lectura de LAPS en defensa: qué ven, a qué corrección y detección llevan | [herramientas-defensa.md](references/herramientas-defensa.md) |
| Herramientas de la comunidad (auditoría, contraseñas, detección, laboratorio): cuál, licencia y precauciones | [herramientas-comunidad.md](references/herramientas-comunidad.md) |
| Sysinternals para AD: AdInsight (LDAP en tiempo real), AD Explorer (instantáneas y comparación), AdRestore (objetos eliminados) | [sysinternals-ad.md](references/sysinternals-ad.md) |
| IdP, IGA, PAM y PKI de código abierto; equipos Linux con AD o Entra; asistentes de IA con acceso al tenant | [alternativas-codigo-abierto.md](references/alternativas-codigo-abierto.md) |
| GitHub, GitLab, Bitbucket y Codeberg: SSO, SCIM, pipelines sin secretos, bajas | [plataformas-codigo.md](references/plataformas-codigo.md) |
| Auditoría de hardening: puntaje de riesgo, 12 categorías, hallazgos con MITRE ATT&CK, informe ejecutivo HTML y hoja de ruta | [auditoria-hardening.md](references/auditoria-hardening.md) |

### Plataformas

| Tarea | Referencia |
|-------|------------|
| Conceptos de AD DS para explicar o formar; ámbitos de grupo, contenedores, consolas | [fundamentos-ad-ds.md](references/fundamentos-ad-ds.md) |
| Diseño, FSMO, GC, niveles funcionales, confianzas, DNS, hora, puertos | [arquitectura.md](references/arquitectura.md) |
| Firewall de los DC: orígenes, puertos RPC fijos, implantación y reversión | [firewall-dc.md](references/firewall-dc.md) |
| Instalar, promover, degradar o actualizar DC; migrar FSMO, SYSVOL y cuentas entre dominios (ADMT) | [despliegue-migracion.md](references/despliegue-migracion.md) |
| Usuarios, grupos, OU, delegación, PSO y GPO | [objetos-gpo.md](references/objetos-gpo.md) |
| Tiers, grupos privilegiados, AdminSDHolder, Protected Users, LAPS, LDAP, NTLM | [seguridad-tier0.md](references/seguridad-tier0.md) |
| Credential Guard, LSA protegida, RDP seguro, firma SMB, retransmisión NTLM, silos de autenticación | [proteccion-credenciales.md](references/proteccion-credenciales.md) |
| Leer SDDL y ACL, derechos peligrosos, permisos ocultos en WMI, Remoting y Registro | [descriptores-acl.md](references/descriptores-acl.md) |
| RC4/AES, krbtgt, SPN, delegación, gMSA, dMSA | [kerberos-cuentas-servicio.md](references/kerberos-cuentas-servicio.md) |
| AD CS (ESC1 a ESC17, asignación fuerte), AD FS, AD LDS | [adcs-adfs-adlds.md](references/adcs-adfs-adlds.md) |
| Autoinscripción, `certreq`, renovación, ML-DSA | [certificados-inscripcion.md](references/certificados-inscripcion.md) |
| Entra Connect (identidad de aplicación), Cloud Sync, PHS/PTA, Seamless SSO | [hibrido-entra.md](references/hibrido-entra.md) |
| Entra ID: roles, PIM, acceso condicional, gobierno, aplicaciones, KQL | [entra-id.md](references/entra-id.md) |
| Unión de equipos, PRT, `dsregcmd`, Hello con Kerberos en la nube, Azure Files | [dispositivos-hello.md](references/dispositivos-hello.md) |
| Política de auditoría, tamaño y canales de registro, eventos, reglas de detección | [auditoria-eventos.md](references/auditoria-eventos.md) |
| Replicación, DNS, bloqueos, inicio de sesión, SYSVOL, GPO | [troubleshooting.md](references/troubleshooting.md) |
| GPO incoherente entre DC o aplicada sin efecto | [gpo-diagnostico.md](references/gpo-diagnostico.md) |
| Papelera, copias, restauración, recuperación del bosque | [backup-recuperacion.md](references/backup-recuperacion.md) |
| Módulos y rutas de Learn, orden de estudio, SC-300 | [formacion-learn.md](references/formacion-learn.md) |

Carga solo la referencia que la tarea necesita.

## Inicio rápido

Requiere RSAT (módulo `ActiveDirectory`) en un equipo unido al dominio. Todo es de solo lectura.

```powershell
Get-ADForest | Select-Object Name, ForestMode, SchemaMaster, DomainNamingMaster, GlobalCatalogs
Get-ADDomain | Select-Object DNSRoot, DomainMode, PDCEmulator, RIDMaster, InfrastructureMaster
Get-ADDomainController -Filter * | Select-Object HostName, Site, OperatingSystem, IsGlobalCatalog, IsReadOnly
repadmin /replsummary
dcdiag /e /q
```

## Scripts incluidos

Los de `getting-started` y `common-patterns` no modifican AD ni Entra. Los de `cambios` **sí**: admiten `-WhatIf` y piden confirmación. Analizados con PSScriptAnalyzer y ejecutados el 2026-12-22 contra un AD y un Entra **simulados**, no contra un dominio real: la primera ejecución va en laboratorio.

Cada `.ps1` tiene junto a él un `.bat` del mismo nombre para ejecutarlo con doble clic, sin abrir PowerShell manualmente. En `cambios/`, el `.bat` primero corre el script con `-WhatIf` (no cambia nada), muestra la vista previa y pide confirmación explícita (`S`/`N`) antes de ejecutar el cambio real. Si un script pide un parámetro obligatorio y no se le pasó por consola (`script.bat -Parametro Valor`), PowerShell lo solicita de forma interactiva en la misma ventana.

| Script | Para qué |
|--------|----------|
| [Get-ADResumenDominio.ps1](sample_codes/getting-started/Get-ADResumenDominio.ps1) | Foto del bosque: niveles, FSMO, DC, papelera, krbtgt, confianzas |
| [Test-ADSalud.ps1](sample_codes/common-patterns/Test-ADSalud.ps1) | Replicación, puertos, servicios y recursos compartidos por DC |
| [Get-ADGruposPrivilegiados.ps1](sample_codes/common-patterns/Get-ADGruposPrivilegiados.ps1) | Miembros recursivos por SID, incluido grupo primario |
| [Get-ADCuentasRiesgo.ps1](sample_codes/common-patterns/Get-ADCuentasRiesgo.ps1) | Higiene: preautenticación, delegación, SPN, sIDHistory, inactivas |
| [Get-ADPermisosDCSync.ps1](sample_codes/common-patterns/Get-ADPermisosDCSync.ps1) | Quién puede replicar secretos o tomar control de la raíz |
| [Get-ADKerberosRC4.ps1](sample_codes/common-patterns/Get-ADKerberosRC4.ps1) | Dependencias de RC4: configuración y eventos |
| [Get-ADSpnUsuarios.ps1](sample_codes/common-patterns/Get-ADSpnUsuarios.ps1) | Cuentas de usuario con SPN, si su servidor sigue existiendo y riesgo |
| [Get-ADCSPlantillasRiesgo.ps1](sample_codes/common-patterns/Get-ADCSPlantillasRiesgo.ps1) | Plantillas con condiciones tipo ESC1 a 4, 9, 13, 15 y 17; con `-ObjetosPKI`, ESC5 |
| [Get-ADConfiguracionDominio.ps1](sample_codes/common-patterns/Get-ADConfiguracionDominio.ps1) | `dSHeuristics`, Pre-Windows 2000, copias, krbtgt, confianzas, propietario de DC, Seamless SSO |
| [Get-ADObjetosAnomalos.ps1](sample_codes/common-patterns/Get-ADObjetosAnomalos.ps1) | Conflictos, SID huérfanos, colisiones de UPN, SPN y nombre de equipo |
| [Get-ADPersistencia.ps1](sample_codes/common-patterns/Get-ADPersistencia.ps1) | Accesos ocultos: credenciales de clave, mapeo de certificados, entidades sombra, DNS comodín, claves KDS |
| [Get-ADCronologiaCambios.ps1](sample_codes/common-patterns/Get-ADCronologiaCambios.ps1) | Qué cambió en Tier 0 y cuándo, por metadatos de replicación, aunque falten registros |
| [Get-ADScriptsInicioSesion.ps1](sample_codes/common-patterns/Get-ADScriptsInicioSesion.ps1) | Scripts editables, con credenciales o en servidores ajenos |
| [Export-GPOAuditoria.ps1](sample_codes/common-patterns/Export-GPOAuditoria.ps1) | Informe de GPO, sin vincular, vacías, `cpassword` en SYSVOL |
| [Get-ADEventosCriticos.ps1](sample_codes/common-patterns/Get-ADEventosCriticos.ps1) | Eventos de seguridad relevantes de todos los DC |
| [Compare-GPOVersiones.ps1](sample_codes/common-patterns/Compare-GPOVersiones.ps1) | Versión de cada GPO en AD y en SYSVOL, DC por DC |
| [Get-EntraRolesPrivilegiados.ps1](sample_codes/common-patterns/Get-EntraRolesPrivilegiados.ps1) | Roles de Entra activos y elegibles, roles con escalada indirecta y cuentas sincronizadas con privilegios |
| [Get-EntraAccesoCondicional.ps1](sample_codes/common-patterns/Get-EntraAccesoCondicional.ps1) | Directivas, bloqueo de autenticación heredada y exclusión de emergencia |
| [Test-EntraCoberturaCA.ps1](sample_codes/common-patterns/Test-EntraCoberturaCA.ps1) | Qué controles de acceso condicional faltan, están en solo informe o a medias |
| [Get-EntraConfiguracionTenant.ps1](sample_codes/common-patterns/Get-EntraConfiguracionTenant.ps1) | Consentimiento, invitados, métodos, dominios, contactos de aviso y credenciales de aplicaciones. `-IncluirBeta`: channel binding |
| [Get-EntraMfaRegistro.ps1](sample_codes/common-patterns/Get-EntraMfaRegistro.ps1) | Métodos MFA por usuario, administradores sin método resistente y afectados por la retirada de SMS |
| [Get-EntraAplicacionesRiesgo.ps1](sample_codes/common-patterns/Get-EntraAplicacionesRiesgo.ps1) | Permisos de Graph de nivel 0 y altos, secretos por vencer, sin propietario. `-IncluirUso`: última actividad |
| [Get-EntraCredencialesFederadas.ps1](sample_codes/common-patterns/Get-EntraCredencialesFederadas.ps1) | En qué repositorios externos confía el tenant y cuáles dependen de un nombre reciclable |
| [Get-ADDelegaciones.ps1](sample_codes/common-patterns/Get-ADDelegaciones.ps1) | Permisos de escritura delegados en raíz, AdminSDHolder y OU |
| [Test-ADProteccionCredenciales.ps1](sample_codes/common-patterns/Test-ADProteccionCredenciales.ps1) | LSA, Credential Guard, WDigest, caché, NTLM, firma SMB, RDP y cola de impresión por equipo |
| [Get-ADDescriptoresRemotos.ps1](sample_codes/common-patterns/Get-ADDescriptoresRemotos.ps1) | Cuentas ajenas con acceso por PowerShell Remoting, WMI o Registro |
| [Get-AzureRbacPrivilegios.ps1](sample_codes/common-patterns/Get-AzureRbacPrivilegios.ps1) | Owner y roles que reparten acceso, acceso elevado, invitados y asignaciones huérfanas |
| [Get-EntraInvitados.ps1](sample_codes/common-patterns/Get-EntraInvitados.ps1) | Invitados inactivos o sin aceptar y ajustes entre organizaciones |
| [Get-IAMEstadoAgentes.ps1](sample_codes/common-patterns/Get-IAMEstadoAgentes.ps1) | Estado, versión y cuenta de agentes y conectores |
| [Export-IAMLineaBase.ps1](sample_codes/common-patterns/Export-IAMLineaBase.ps1) | Exportar la configuración y detectar desviaciones |
| [Invoke-ADHardeningAudit.ps1](sample_codes/common-patterns/Invoke-ADHardeningAudit.ps1) | Auditoría completa de hardening: puntaje de riesgo, informe ejecutivo HTML autónomo, hallazgos priorizados y hoja de ruta; detalle en [auditoria-hardening.md](references/auditoria-hardening.md) |

| Script que hace cambios | Para qué |
|-------------------------|----------|
| [Invoke-ADRemediacion.ps1](sample_codes/cambios/Invoke-ADRemediacion.ps1) | Corregir hallazgos aprobados fila por fila, con registro y reversión |
| [Sync-IAMCicloVida.ps1](sample_codes/cambios/Sync-IAMCicloVida.ps1) | Altas, cambios y bajas desde RR. HH.; sin `-Aplicar` solo muestra el plan |
| [Invoke-IAMBaja.ps1](sample_codes/cambios/Invoke-IAMBaja.ps1) | Baja urgente en AD y Entra |
| [New-EntraCASoloInforme.ps1](sample_codes/cambios/New-EntraCASoloInforme.ps1) | Directivas base de acceso condicional en solo informe |
| [New-GmsaServicio.ps1](sample_codes/cambios/New-GmsaServicio.ps1) | Crear una gMSA con grupo de hosts autorizado |

### Scripts sin el módulo ActiveDirectory (sin RSAT)

Todo lo de `sample_codes/sin-modulo-rsat/` es de solo lectura. Los `.ps1` necesitan el módulo `ActiveDirectory` (y `GroupPolicy` en el caso de GPO), igual que el resto de la skill, con su `.bat` de doble clic de siempre. Cada uno trae además un **`-CMD.bat`**: la misma información, pero usando solo lo que trae Windows (`dsquery`, `dsget`, `net`, `ldifde -f`, `nltest`, `wevtutil`, `certutil`), para un equipo sin RSAT o sin permiso para instalar módulos de PowerShell. `Inventario-AD-CMD.bat` y `Auditoria-AD-Complementaria-CMD.bat` solo existen en esta forma, sin un `.ps1` equivalente, porque su razón de ser es no depender de ningún módulo.

Todos los HTML son responsivos (`viewport`, columnas que se ajustan en pantallas angostas). Las tablas de los `.ps1` se pueden ordenar haciendo clic en cualquier encabezado de columna; `Leer-Usuarios-Equipos.ps1` e `Inventario-GPO.ps1` ya lo traían de fábrica. Los `-CMD.bat` **no** tienen esa ordenación por clic: todos usan `setlocal EnableDelayedExpansion`, donde el `!` que el orden por clic necesita (`!=`, `!isNaN`) puede interpretarse como variable y corromper el HTML generado, así que para esos se priorizó que el script siga siendo confiable sobre añadir una función que no se podía probar contra un dominio real.

| Script | Para qué | Equivalente sin RSAT |
|--------|----------|------------------------|
| [Reporte-AD-Admins.ps1](sample_codes/sin-modulo-rsat/Reporte-AD-Admins.ps1) | Miembros de los 10 grupos privilegiados, con historial de altas y bajas entre ejecuciones y eventos de seguridad asociados | [Reporte-AD-Admins-CMD.bat](sample_codes/sin-modulo-rsat/Reporte-AD-Admins-CMD.bat) |
| [Clasificar-OUs.ps1](sample_codes/sin-modulo-rsat/Clasificar-OUs.ps1) | Clasifica las OU del dominio por palabra clave en el nombre (controladores, administración, servidores, equipos, usuarios, grupos, deshabilitadas) | [Clasificar-OUs-CMD.bat](sample_codes/sin-modulo-rsat/Clasificar-OUs-CMD.bat) |
| [Reporte-Cuentas-Riesgo.ps1](sample_codes/sin-modulo-rsat/Reporte-Cuentas-Riesgo.ps1) | Deshabilitadas, contraseña que nunca expira, inactivas, equipos inactivos y cuentas `svc*` | [Reporte-Cuentas-Riesgo-CMD.bat](sample_codes/sin-modulo-rsat/Reporte-Cuentas-Riesgo-CMD.bat) |
| [Leer-Usuarios-Equipos.ps1](sample_codes/sin-modulo-rsat/Leer-Usuarios-Equipos.ps1) | Inventario completo de usuarios y equipos con sus datos y grupos, en HTML buscable y en árbol por OU | [Leer-Usuarios-Equipos-CMD.bat](sample_codes/sin-modulo-rsat/Leer-Usuarios-Equipos-CMD.bat) |
| [Inventario-GPO.ps1](sample_codes/sin-modulo-rsat/Inventario-GPO.ps1) | Inventario de GPO con vínculos, filtros WMI, a quién se aplica cada una (filtrado de seguridad) y todos sus atributos de AD | [Inventario-GPO-CMD.bat](sample_codes/sin-modulo-rsat/Inventario-GPO-CMD.bat) |
| — | Inventario general del dominio (usuarios, grupos, equipos, OU, confianzas, sitios, FSMO, gMSA, FGPP) solo con `ldifde` y `dsquery` | [Inventario-AD-CMD.bat](sample_codes/sin-modulo-rsat/Inventario-AD-CMD.bat) |
| — | Indicios de riesgo adicionales: delegación, SPN, `sIDHistory`, `adminCount`, AS-REP, LAPS ausente, Spooler en los DC, permisos de replicación en la raíz, plantillas de AD CS, firma LDAP/SMB | [Auditoria-AD-Complementaria-CMD.bat](sample_codes/sin-modulo-rsat/Auditoria-AD-Complementaria-CMD.bat) |

## Plantillas

| Plantilla | Para qué |
|-----------|----------|
| [evaluacion-integracion.md](assets/evaluacion-integracion.md) | Evaluar una aplicación o plataforma nueva, con dictamen |
| [estandar-tecnico.md](assets/estandar-tecnico.md) | Redactar un estándar con requisitos verificables |
| [solicitud-cambio.md](assets/solicitud-cambio.md) | Preparar, aprobar, revertir y cerrar un cambio |
| [registro-hallazgos.csv](assets/registro-hallazgos.csv) | Seguimiento de vulnerabilidades y remediación |
| [informe-auditoria.md](assets/informe-auditoria.md) | Informe ejecutivo periódico de auditoría/hardening para gerencia, con plan de remediación y comparación histórica |
| [revision-acceso-privilegiado.md](assets/revision-acceso-privilegiado.md) | Certificar periódicamente quién debe seguir en un grupo o rol privilegiado |
| [alta-baja-usuario.md](assets/alta-baja-usuario.md) | Joiner/mover/leaver: alta, cambio de puesto o baja de una identidad |
| [excepcion-politica.md](assets/excepcion-politica.md) | Documentar y aprobar un incumplimiento continuo de un estándar, con riesgo aceptado |
| [solicitud-acceso-temporal.md](assets/solicitud-acceso-temporal.md) | Acceso privilegiado temporal (PIM/JIT) con justificación, aprobación y expiración |
| [revision-cuentas-servicio.md](assets/revision-cuentas-servicio.md) | Inventario y revisión periódica de cuentas de servicio y gMSA/dMSA |
| [informe-incidente.md](assets/informe-incidente.md) | Documentar un incidente de identidad: cronología, alcance, contención y causa raíz |

Al adaptar un script, conserva `Export-Csv -NoTypeInformation -Encoding UTF8` y el filtrado en servidor (`-LDAPFilter`), no con `Where-Object`.

## Cambios recientes que rompen cosas

| Cambio | Estado | Qué comprobar |
|--------|--------|---------------|
| RC4 en Kerberos (CVE-2026-20833, KB5073381) | Aplicación obligatoria desde las actualizaciones de julio de 2026; sin modo auditoría | Eventos KDCSVC 201 a 209, cuentas con SPN sin claves AES, keytabs |
| KerberLoss (CVE-2026-25177) y ResetNightmare (CVE-2026-27912) | Corregidas en marzo y abril de 2026 | Todos los DC parcheados; `Get-ADObjetosAnomalos.ps1` para SPN y UPN sospechosos |
| Asignación fuerte de certificados (KB5014754) | Aplicación completa; la clave de reversión dejó de admitirse el 2025-09-09 | Evento 39 en DC, extensión SID en certificados |
| SSO con credenciales derivadas de NTLMv1 (KB5066470) | Bloqueado por defecto desde 2026-10-13 en Windows 11 24H2+ y Server 2025 sin Credential Guard | Eventos NTLM 4024 y 4025, Wi-Fi y VPN con MS-CHAPv2 |
| Seamless SSO (`AZUREADSSOACC$`) | RC4 ya no es el cifrado por defecto (aplicación completa en julio de 2026); channel binding disponible en Graph `beta` | Cifrado AES, clave con menos de 30 días: [hibrido-entra](references/hibrido-entra.md) |
| LDAP signing en Windows Server 2025 | Exigido por defecto en implementaciones nuevas | Eventos 2886 a 2889 |
| Entra Connect Sync | Versión 2.6.84.0 o posterior y autenticación basada en aplicación antes del 2027-04-07, o la sincronización se detiene | Versión instalada y método de autenticación |
| Acceso condicional a "todos los recursos" con exclusiones | Cambio por fases desde marzo de 2026 | Aplicaciones que empiecen a pedir MFA; quitar exclusiones de recursos |
| Directivas de riesgo heredadas de ID Protection | Retiradas el 2026-10-01 | Que existan sus equivalentes en acceso condicional |
| MFA obligatoria en Azure, fase 2 (CLI, PowerShell, IaC, API) | Vigente; el aplazamiento terminó el 2026-07-01 | Usuarios usados como cuentas de servicio |
| Microsoft Graph PowerShell, inicio de sesión por navegador | Desde el 2027-02-23 falla con la aplicación predeterminada en 2.36.0 o anterior | Actualizar a 2.37.0 o posterior: afecta a los scripts de Entra de esta skill |
| Sujeto OIDC de GitHub Actions | Desde el 2026-07-15 lleva identificadores en repositorios nuevos, renombrados o transferidos | Credenciales federadas que dejarían de coincidir: `Get-EntraCredencialesFederadas.ps1` |
| SMS y voz de Microsoft como MFA | Retirada desde el **2027-02-01**; administradores globales activos y externos, 2027-07-01 | `Get-EntraMfaRegistro.ps1`, columna `SoloTelefono` |
| Grupos dinámicos con `memberOf` | La versión anterior terminó el 2026-11-03: conservan miembros antiguos | [entra-id](references/entra-id.md), consulta de grupos congelados |
| Fuga de datos de Entra Connect Health | Correos de contactos y administradores expuestos entre julio y noviembre de 2026 | Suplantación dirigida; contactos del tenant: [hibrido-entra](references/hibrido-entra.md) |
| Nivel funcional para DC con Server 2025 | El dominio y el bosque deben estar en 2016 o superior | `ForestMode`, `DomainMode` |

## Prácticas principales

- Mínimo dos DC por dominio, todos GC salvo motivo concreto; nada más instalado en ellos.
- Menos de cinco personas con equivalencia a Domain Admins y ninguna cuenta de servicio; Enterprise Admins y Schema Admins vacíos fuera de uso.
- Una credencial de Tier 0 solo se escribe en un PAW de Tier 0.
- gMSA o dMSA para servicios; Windows LAPS en todos los equipos y también en DSRM.
- Copias de al menos dos DC por dominio, sin conexión o inmutables, con restauración probada.

## Consultar más en Microsoft Learn

| Tema | Cómo encontrarlo |
|------|------------------|
| Mejores prácticas de seguridad | `microsoft_docs_search(query="Best practices for securing Active Directory")` |
| Modelo de niveles | `microsoft_docs_fetch(url="https://learn.microsoft.com/windows-server/identity/ad-ds/tier-model")` |
| Controles prioritarios de identidad | `microsoft_docs_fetch(url="https://learn.microsoft.com/security/saf/scenarios/minimize-damage/ai-enabled-attacks-secure-identity-stores-and-systems")` |
| RC4 en Kerberos | `microsoft_docs_fetch(url="https://learn.microsoft.com/windows-server/security/kerberos/detect-remediate-rc4-kerberos")` |
| Novedades de AD DS | `microsoft_docs_search(query="What's new in Active Directory Domain Services Windows Server 2025 functional level")` |
| Error de replicación concreto | `microsoft_docs_search(query="Active Directory replication error <código>")` |
| Cmdlet concreto | `microsoft_docs_search(query="<Cmdlet> ActiveDirectory module")` |
| Ejemplos de PowerShell | `microsoft_code_sample_search(query="<tarea> Active Directory", language="powershell")` |

### Alternativa por CLI

Si el servidor MCP de Learn no está disponible, usa `mslearn` (`npx @microsoft/learn-cli <comando>`, o instalación global con `npm install -g @microsoft/learn-cli`):

| Herramienta MCP | Comando CLI |
|-----------------|-------------|
| `microsoft_docs_search(query: "...")` | `mslearn search "..."` |
| `microsoft_code_sample_search(query: "...", language: "...")` | `mslearn code-search "..." --language ...` |
| `microsoft_docs_fetch(url: "...")` | `mslearn fetch "..."` |
