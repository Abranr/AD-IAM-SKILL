# Herramientas de la comunidad para AD y Entra

Los scripts de esta skill cubren lo frecuente sin instalar nada. Cuando haga falta más profundidad, elige de aquí. Repositorios leídos el 2026-12-22: comprueba versión, licencia y estado antes de usarlos. Las estrellas miden popularidad, no calidad ni seguridad.

## Antes de ejecutar cualquiera

1. **Autorización por escrito** del dueño del entorno. Varias generan el mismo tráfico que un reconocimiento hostil: avisa al SOC con cuenta, equipo y horario.
2. Descarga desde el repositorio oficial o la galería oficial, fija una versión y revisa el código. **Nunca** `IEX (Invoke-WebRequest ...)`, aunque el README lo proponga: ejecuta lo que haya en ese momento, sin revisión.
3. Primero en laboratorio. Cuenta con el mínimo de lectura; casi ninguna necesita Domain Admin para informar.
4. El informe es un mapa de debilidades: guárdalo cifrado, con acceso limitado y fecha de borrado.
5. No ejecutes la corrección que genera la herramienta sin pasar por control de cambios.

## Auditar AD

| Herramienta | Para qué | Licencia | Cambia algo |
|-------------|----------|----------|-------------|
| [PingCastle](https://github.com/netwrix/pingcastle) | Puntuación de riesgo de un dominio y mapa de confianzas | Non-Profit OSL 3.0: revisar las condiciones de uso comercial | No |
| [Testimo](https://github.com/EvotecIT/Testimo) | Pruebas de salud y configuración de bosque, dominio y DC | Sin archivo de licencia en la raíz | No |
| [AsBuiltReport.Microsoft.AD](https://github.com/AsBuiltReport/AsBuiltReport.Microsoft.AD) | Documentar el AD tal como está | MIT | No |
| [ORADAD](https://github.com/ANSSI-FR/ORADAD) | Extraer datos de AD para analizarlos fuera (ANSSI) | GPL | No |
| [ADeleg](https://github.com/mtth-bfft/adeleg) | Inventario de delegaciones y ACL no heredadas | El README cita `LICENSE.md`, que no está en la raíz | No |
| [AD ACL Scanner](https://github.com/canix1/ADACLScanner) | Informar y comparar permisos de objetos | Ms-PL | No |
| [Adalanche](https://github.com/lkarlslund/Adalanche) | Grafo de quién puede tomar control de qué, en un solo ejecutable | AGPLv3 | No. LDAP **sin cifrar** por defecto: usa `--tlsmode TLS`. Puede alertar a Defender for Identity |
| [BloodHound CE](https://github.com/SpecterOps/BloodHound) | Rutas de ataque de AD y Entra. En defensa: qué permiso cortar para eliminar más rutas | Apache 2.0 | No. La recolección con SharpHound suele bloquearla el antivirus: acuérdalo con el SOC |
| [PlumHound](https://github.com/PlumHound/PlumHound) | Convierte los datos ya recolectados de BloodHound en informes HTML/CSV para equipos azules: cuentas Kerberoasteables, rutas a Domain Admins, quién puede hacer DCSync | GPLv3 | No. Solo lee la base Neo4j de BloodHound, no recolecta nada nuevo |
| [ADeleginator](https://github.com/techspence/ADeleginator) | Resume lo inseguro que encuentra ADeleg | Commons Clause: limita el uso comercial | No |
| [ADEssentials](https://github.com/EvotecIT/ADEssentials) | Cmdlets de operación: SPN y DNS duplicados, LDAPS, DFSR, confianzas | Sin archivo de licencia en la raíz | Según el cmdlet |
| [ScriptSentry](https://github.com/techspence/ScriptSentry) | Scripts de inicio de sesión peligrosos | MIT | No; lee rutas UNC citadas |
| [AD Miner](https://github.com/Mazars-Tech/AD_Miner) | Informe web con indicadores en el tiempo a partir de los datos de BloodHound | GPLv3 | No. Necesita la recolección de BloodHound |
| [ImproHound](https://github.com/improsec/ImproHound) | Qué relaciones rompen el modelo de niveles, exportadas a CSV | Apache 2.0 | No. Sin cambios desde 2022: comprobar que admite tu versión de BloodHound |
| [ADRecon](https://github.com/adrecon/ADRecon) | Inventario de AD en Excel. Usa este repositorio: la copia de `sense-of-security` remite a él | AGPLv3 | No |
| [CleanupMonster](https://github.com/EvotecIT/CleanupMonster) | Retirar por fases equipos obsoletos, sIDHistory y gMSA sin uso | MIT | **Sí**: deshabilita, mueve y borra. Empezar en simulación |
| [Guerrilla](https://github.com/jimrtyler/Guerrilla) | Evaluación sin agente de AD local (211 controles) y también de Entra ID/Azure/Intune/M365 (257) y Google Workspace (190), cada informe compara contra el anterior. Mapea a CISA SCuBA, EIDSCA, CIS y NIST 800-53 | CC BY 4.0: exige atribución, permite uso comercial | No. Requiere PowerShell 7+; para AD, un equipo unido al dominio o RSAT con lectura; para Entra/M365, un registro de aplicación de solo lectura con secreto que expira. Algún antivirus puede marcar como malicioso los archivos de detección de ataques de AD |
| [IDWolf](https://github.com/g4bri-3l3/IDWolf) | Recolecta una vez (AD y Entra ID) y analiza la instantánea sin conexión: 136 controles de AD y 75 de Entra ID, con rutas de ataque y mapeo a NIS2, ISO 27001, DORA y GDPR | MIT | No para la recolección y el análisis (ambos locales, sin llamadas salientes revisadas). **Sí** si activas el paso opcional de IA: envía un prompt seudonimizado a Gemini, solo tras confirmar o con `-SendToAI`; déjalo apagado si el informe es confidencial. Muy temprano (6 commits, 0 estrellas): el propio README dice que el recolector de Entra solo se probó contra un tenant de pruebas pequeño y que la vía de recolección de equipos de grupo de trabajo no se probó contra un dominio real |
| [ADSentinel](https://github.com/0xploitNinja/ADSentinel) | Enumeración LDAP al estilo BloodHound y más de 64 controles (30 de enumeración, 34 de políticas técnicas), con pasos de corrección y comandos de PowerShell por hallazgo | MIT | No. Solo AD local (en VM incluido); no soporta Entra ID y solo parcialmente AD DS en Azure |

## AD CS, Kerberos y GPO

| Herramienta | Para qué | Licencia | Cambia algo |
|-------------|----------|----------|-------------|
| [Locksmith](https://github.com/jakehildreth/Locksmith) | Encontrar y corregir configuraciones de AD CS | MIT | Solo en los modos de corrección |
| [Kerberos-Crypto](https://github.com/microsoft/Kerberos-Crypto) (Microsoft) | Uso de RC4 y claves por cuenta a partir de 4768 y 4769 | MIT | No |
| [Reset-KrbTgt-Password](https://github.com/zjorz/Public-AD-Scripts) | Restablecer krbtgt de DC y RODC con simulación previa | GPL | **Sí**; tiene modo de prueba con cuentas ficticias |
| Convergencia de AD y SYSVOL (mismo repositorio) | Medir cuánto tarda en replicar un cambio | GPL | **Sí**: crea un objeto o archivo temporal |
| [GPOZaurr](https://github.com/EvotecIT/GPOZaurr) | GPO huérfanas, permisos, contenido | Sin archivo de licencia en la raíz | Según el cmdlet |
| [PSPKI](https://github.com/PKISolutions/PSPKI) | Administrar CA y plantillas con más cmdlets que el módulo de Windows | Ms-PL | Según el cmdlet |
| [PSPKIAudit](https://github.com/GhostPack/PSPKIAudit) | Buscar en la base de la CA certificados emitidos con abuso de plantilla | Ms-PL | No. Sin cambios desde 2024: para la configuración usa Locksmith |
| [HardenAD](https://github.com/LoicVeirman/HardenAD) | Implantar niveles, delegación y GPO de endurecimiento | GPLv3 | **Sí, a gran escala**: solo tras ensayo completo |

## Contraseñas

| Herramienta | Para qué | Licencia | Cambia algo |
|-------------|----------|----------|-------------|
| [Lithnet Password Protection](https://github.com/lithnet/ad-password-protection) | Rechazar contraseñas filtradas o con palabras prohibidas, sin Internet ni licencia de Entra | MIT | **Sí**: instala un filtro en todos los DC |
| [DSInternals](https://github.com/MichaelGrafnetter/DSInternals) | Auditar contraseñas repetidas, débiles o filtradas; revisar credenciales de clave; recuperar un DC | MIT | Tiene cmdlets que modifican la base |
| [Lithnet Access Manager](https://github.com/lithnet/access-manager) | Portal para LAPS, BitLocker y acceso temporal de administrador | Licencia propia: leerla | **Sí** |
| [PasswordSolution](https://github.com/EvotecIT/PasswordSolution) | Avisos de caducidad a usuarios, jefes y dueños de cuentas de servicio | MIT | No en AD; **envía correo**: probar con un destinatario propio |
| [DPAT](https://github.com/clr2of8/DPAT) | Cruza un volcado de `ntds.dit` ya autorizado con un archivo de contraseñas descifradas (Hashcat o John) y da estadísticas: contraseñas repetidas, cuántas cuentas de un grupo las comparten, informe HTML con enlaces | MIT | No; lee los dos archivos que le pases |

- Un filtro de contraseñas carga código en LSASS de cada DC. Trátalo como cambio de Tier 0: primero en laboratorio, un DC, y plan de retirada. La alternativa de Microsoft es Entra Password Protection; no instales los dos sin haberlo probado.
- La auditoría con DSInternals **extrae los hashes de todo el dominio** (replicación o copia de `ntds.dit`). Solo con autorización escrita, en un equipo Tier 0 sin red, entregando nombres de cuenta y nunca hashes, y borrando el material al terminar. Dispara la alerta de DCSync.

Cuidado con las correcciones de plantillas: algunas sugieren `Set-ADObject -Replace @{'msPKI-Enrollment-Flag' = 2}`. Ese atributo es una máscara de bits y el reemplazo **borra las demás opciones** (autoinscripción, publicación en AD). Lee el valor, guárdalo y escribe el valor anterior `-bor 2`.

## Entra ID y Microsoft 365

| Herramienta | Para qué | Licencia | Cambia algo |
|-------------|----------|----------|-------------|
| [Zero Trust Assessment](https://learn.microsoft.com/security/zero-trust/assessment/overview) | Evaluación de siete pilares con informe. La mantienen empleados de Microsoft, sin soporte oficial | MIT | No |
| [Maester](https://github.com/maester365/maester) | Pruebas automáticas de configuración, aptas para ejecución programada | MIT | No |
| [ScubaGear](https://github.com/cisagov/ScubaGear) | Cumplimiento con la línea base SCuBA de CISA | CC0 | No |
| [EntraFalcon](https://github.com/CompassSecurity/EntraFalcon) | Privilegios y objetos de riesgo, con informe navegable | MIT | No |
| [AzADServicePrincipalInsights](https://github.com/JulianHayward/AzADServicePrincipalInsights) | Entidades de servicio, permisos y credenciales | MIT | No |
| [EntraExporter](https://github.com/microsoft/EntraExporter) | Exportar la configuración a JSON para línea base | MIT | No |
| [Microsoft365DSC](https://github.com/microsoft/Microsoft365DSC) | Configuración como código y detección de desviaciones | MIT | Al aplicar, **sí** |
| [EasyPIM](https://github.com/kayasax/EasyPIM) | Administrar PIM en bloque | MIT | **Sí** |
| [EntraOps](https://github.com/Cloud-Architekt/EntraOps) | Clasificar privilegios de Entra, Graph, Intune, Defender y Azure por niveles y seguir sus cambios | MIT, con aviso sobre uso comercial y servicios gestionados | Al asignar grupos o unidades administrativas, **sí** |
| [AzurePrivilegedIAM](https://github.com/Cloud-Architekt/AzurePrivilegedIAM) | Los mismos niveles, como archivos JSON de consulta | MIT | No |
| [azure-tiering](https://github.com/emiliensocchi/azure-tiering) | Niveles de roles y permisos según rutas de ataque conocidas | GPLv3 | No |
| [Prowler](https://github.com/prowler-cloud/prowler) | Cumplimiento en Azure, Microsoft 365 y otras nubes | Apache 2.0 | No |
| [CLI for Microsoft 365](https://github.com/pnp/cli-microsoft365) | Administrar Microsoft 365 desde cualquier sistema | MIT | **Sí** |
| [Graph X-Ray](https://github.com/merill/graphxray) | Ver qué llamada a Graph hace cada clic del portal, para automatizar | AGPLv3 | No. Es una extensión que ve tu sesión de administrador: solo en tenant de pruebas |
| [ConditionalAccessBaseline](https://github.com/j0eyv/ConditionalAccessBaseline) | Conjunto de directivas por tipo de persona | MIT | Al importar, **sí** |
| [Microsoft Entra PowerShell](https://github.com/microsoftgraph/entra-powershell) (Microsoft) | Cmdlets de Entra más sencillos sobre el SDK de Graph; ayuda a migrar desde AzureAD | MIT | **Sí**, según el cmdlet |
| [MSIdentityTools](https://github.com/AzureAD/MSIdentityTools) (Microsoft) | Informe de consentimientos por riesgo, administradores sin MFA, inactivos, decodificar tokens y SAML | MIT | Según el cmdlet: `Export-`, `Find-` y `Get-` no |
| [M365-Assess](https://github.com/Galvnyz/M365-Assess) | Evaluación de Microsoft 365 con informe sin conexión y marcos de cumplimiento. PowerShell 7.6 | MIT | No |
| [Monkey365](https://github.com/silverhack/monkey365) | Evaluación de Entra, Microsoft 365 y Azure sin instalar otros módulos | Apache 2.0 | No |
| [365Inspect](https://github.com/soteria-security/365Inspect) | 392 revisiones de Entra y Microsoft 365, con correspondencia a CIS. PowerShell 7.4 | MIT | No |
| [M365IdentityPosture](https://github.com/Noble-Effeciency13/M365IdentityPosture) | Inventario de contextos de autenticación y documentación de paquetes de acceso | MIT | No |
| [ConditionalAccessDocumentation](https://github.com/nicolonsky/ConditionalAccessDocumentation) | Pasar las directivas a CSV legible para revisarlas con el negocio | MIT | No. Usa Graph `beta` |
| [DCToolbox](https://github.com/DanielChronlund/DCToolbox) | Documentar, simular y desplegar acceso condicional | Sin archivo de licencia en la raíz | **Sí, y es peligroso**: incluye funciones que borran directivas y simulan robo o destrucción de datos. Importar solo la función revisada |
| [entra-export-template](https://github.com/aaronparker/entra-export-template) | Programar EntraExporter en GitHub Actions o Azure Pipelines | MIT | No. Usa un secreto: cambiarlo por identidad federada, y repositorio **privado** |
| [Azure Governance Visualizer](https://github.com/Azure/Azure-Governance-Visualizer) (Microsoft) | RBAC y directivas de todo Azure, desde el grupo de administración raíz | MIT | No |
| [ROADtools](https://github.com/dirkjanm/ROADtools) | Explorar sin conexión un volcado de Entra | MIT | No, pero es de uso ofensivo habitual: alerta y exige aviso al SOC |

Zero Trust Assessment: requiere PowerShell 7.6 o posterior en su versión de desarrollo. Usa una carpeta nueva: una ejecución normal ofrece **borrar el contenido** de la carpeta de salida, y en integración continua lo borra sin preguntar.

```powershell
Install-Module ZeroTrustAssessment -Scope CurrentUser
Connect-ZtAssessment -Tenant contoso.onmicrosoft.com
Invoke-ZtAssessment -Path C:\Evaluacion\2026-12 -Pillar Identity
```

EntraFalcon usa por defecto aplicaciones de Microsoft con permisos ya consentidos: puede activar detecciones y no pasa por el consentimiento del tenant. Acuérdalo antes.

## Detección, evidencia y registros

| Herramienta | Para qué | Licencia | Cambia algo |
|-------------|----------|----------|-------------|
| [Microsoft-Extractor-Suite](https://github.com/invictus-ir/Microsoft-Extractor-Suite) | Recoger evidencia de Entra, Microsoft 365 y Azure en un incidente | GPLv2 | No |
| [Untitled Goose Tool](https://github.com/cisagov/untitledgoosetool) | Lo mismo, de CISA | CC0 | No |
| [Hayabusa](https://github.com/Yamato-Security/hayabusa) | Cronología a partir de `.evtx` con reglas Sigma | RPL 1.5: revisar | No |
| [LogonTracer](https://github.com/JPCERTCC/LogonTracer) | Grafo de inicios de sesión para encontrar cuentas usadas por un intruso | BSD-3 | No. La versión 2 puede enviar datos a un servicio de IA externo: desactívalo con registros reales |
| [windows-event-forwarding](https://github.com/palantir/windows-event-forwarding) | Suscripciones WEF listas (Kerberos, NTLM, CA, AD FS, GPO) | MIT | Sus GPO, **sí**. Sin cambios desde 2019 |
| [Windows-auditing-baseline](https://github.com/mdecrevoisier/Windows-auditing-baseline) | Política de auditoría con relación evento y técnica ATT&CK | MIT | Sus GPO, **sí** |
| [EnableWindowsLogSettings](https://github.com/Yamato-Security/EnableWindowsLogSettings) | Guía de qué registros activar para usar reglas Sigma | GPLv3 | Su script, **sí** |
| [WELA](https://github.com/Yamato-Security/WELA) | Comprobar si la auditoría y el tamaño de registro bastan para las reglas Sigma | MIT | `audit-settings` y `audit-filesize` no; `configure` **sí** |
| [ADTimeline](https://github.com/ANSSI-FR/ADTimeline) | Cronología forense por metadatos de replicación, en línea o desde `ntds.dit` (ANSSI) | GPLv3 | No. Pide sesión elevada. Versión corta: `Get-ADCronologiaCambios.ps1` |
| [Chainsaw](https://github.com/WithSecureLabs/chainsaw) | Buscar en `.evtx` con reglas Sigma en minutos | GPLv3 | No |
| [DeepBlueCLI](https://github.com/sans-blue-team/DeepBlueCLI) | Lo mismo en PowerShell, más didáctico. Sin cambios desde 2023 | GPLv3 | No. El antivirus avisa por sus muestras |
| [WatchAD](https://github.com/Qianlitp/WatchAD) | Detección en caliente sobre el registro de eventos: ACL modificada, GPO nueva creada, relay NTLM, delegación RBCD sospechosa, cuentas señuelo | GPLv3 | No. De Qihoo 360: solo liberaron la parte basada en eventos, no el análisis de tráfico Kerberos de la versión completa; sin cambios recientes, revisar que las reglas sigan vigentes antes de confiar en ellas |
| [Scripts de Defender for Identity](https://github.com/microsoft/Microsoft-Defender-for-Identity) (Microsoft) | Requisitos y dimensionado del sensor, auditoría SACL y permisos de la gMSA | MIT | Leer cada script |
| [sysmon-modular](https://github.com/olafhartong/sysmon-modular) | Configuración de Sysmon por módulos, con perfil para DC | MIT | **Sí** al desplegar: ajustar antes el volumen |
| [sysmon-config](https://github.com/SwiftOnSecurity/sysmon-config) | Configuración de Sysmon comentada línea a línea, para aprender. Sin cambios desde 2021 | Sin archivo de licencia en la raíz | **Sí** al desplegar |

Colecciones de consultas KQL. Ninguna funciona sin ajustarla: comprueba tabla, umbral y exclusiones, y mide falsos positivos una semana.

| Colección | Qué aprovechar | Licencia |
|-----------|----------------|----------|
| [Hunting-Queries-Detection-Rules](https://github.com/Bert-JanP/Hunting-Queries-Detection-Rules) | Acceso condicional, cuenta de emergencia, código de dispositivo, Defender for Identity. Pide citar al autor | BSD-3 |
| [Sentinel-Queries](https://github.com/reprise99/Sentinel-Queries) | Rol asignado fuera de PIM, primer cambio de directiva, credencial agregada a una aplicación, delegación sin restricciones | MIT |
| [AzSentinelQueries](https://github.com/f-bader/AzSentinelQueries) | Permisos de API peligrosos y secretos en aplicaciones privilegiadas | Sin archivo de licencia en la raíz |

Cómo aplicarlo: [auditoria-eventos.md](auditoria-eventos.md).

## Infraestructura como código y GPO

| Herramienta | Para qué | Licencia | Cambia algo |
|-------------|----------|----------|-------------|
| [ActiveDirectoryDsc](https://github.com/dsccommunity/ActiveDirectoryDsc) | Declarar dominio, OU, grupos y cuentas con DSC | MIT | **Sí** |
| [active-directory-firewall](https://github.com/MichaelGrafnetter/active-directory-firewall) | GPO de firewall para DC: [firewall-dc.md](firewall-dc.md) | MIT | **Sí** |
| [Windows-2022-CIS](https://github.com/ansible-lockdown/Windows-2022-CIS) | Aplicar CIS a Server 2022 con Ansible | MIT | **Sí**, muchos ajustes: probar por secciones |
| [adsys](https://github.com/ubuntu/adsys) | GPO de AD en equipos Ubuntu | GPLv3 | **Sí** |
| [Policy Plus](https://github.com/Fleex255/PolicyPlus) | Editor de directiva **local**, útil para saber qué registro toca cada ajuste | CC BY 4.0 | **Sí**, en el equipo local |
| [HardeningKitty](https://github.com/scipag/HardeningKitty) | Comparar un Windows con CIS, Microsoft o BSI. Pensado para sistemas en inglés | MIT | `Audit` y `Config` no; `HailMary` y `GPO` **sí**. Su copia no recupera todo |
| [AaronLocker](https://github.com/microsoft/AaronLocker) (Microsoft) | Crear y mantener AppLocker o App Control, útil en PAW. Sin cambios desde 2022 | MIT | **Sí**: empezar en auditoría |

## Laboratorio

| Herramienta | Para qué | Licencia |
|-------------|----------|----------|
| [AutomatedLab](https://github.com/AutomatedLab/AutomatedLab) | Levantar bosques, CA y servidores en Hyper-V o Azure. Úsalo para ensayar los cambios de esta skill | MIT |
| [GOAD](https://github.com/Orange-Cyberdefense/GOAD) | AD vulnerable a propósito, para comprobar que tus detecciones funcionan | GPLv3 |
| [EntraGoat](https://github.com/Semperis/EntraGoat) | Lo mismo en un tenant de **prueba** | MIT |
| [BadBlood](https://github.com/davidprowe/BadBlood) | Llena un dominio de laboratorio con miles de objetos (usuarios, grupos, equipos, permisos) aleatorios, distintos cada vez: para practicar con BloodHound u otra herramienta de inventario sobre algo que no esté vacío ni sea el mismo guion de siempre | GPLv3 |
| [SMAD-X](https://github.com/JM2K69/SMAD-X) | Simula un AD completo sin infraestructura real: niveles Tier 0/1/2, GPO vinculadas a dominio y OU, visor de delegaciones con export a CSV, y rutas de ataque (Kerberoasting, AS-REP roasting, delegación, propietarios) resaltadas en un grafo; trae 28 reglas de auditoría y 12 laboratorios de rutas de ataque calificados en automático | CC BY-NC 4.0: **no** permite uso comercial sin permiso escrito. Sin versión publicada todavía (sin releases); en desarrollo activo (157 commits, hoja de ruta con soporte multi-dominio pendiente) |

Los vulnerables, en red aislada y sin confianza, credenciales ni sincronización con nada real. Nunca en el tenant de la empresa. BadBlood exige Domain Admin y Schema Admin para ejecutarse: solo en el propio laboratorio, nunca contra un dominio real; su autor avisa de que no se hace responsable de limpiarlo después.

## Popularidad

Estrellas aproximadas según las páginas de temas de GitHub (copias de septiembre y octubre de 2026): Prowler 14 900, GOAD 8 400, LogonTracer 3 300, PingCastle 3 000, AutomatedLab 2 200, Adalanche 2 200, DSInternals 2 000, Policy Plus 1 900, Locksmith 1 600, GPOZaurr 1 200. El de firewall de DC tiene unas 110 y es de los más útiles.

Populares que se dejaron fuera a propósito:

| Repositorio | Motivo |
|-------------|--------|
| NetExec, CrackMapExec, Impacket, kerbrute, PowerView/PowerSploit, linWinPwn, DeathStar y guías de explotación | Ofensivos: no aportan a administrar ni defender. Pertenecen a una prueba de intrusión contratada. Lo que comprueban, leído en defensa: [herramientas-defensa](herramientas-defensa.md) |
| lazywinadmin/PowerShell | Scripts sueltos sin documentación conjunta: revisar uno a uno si hace falta |
| Azure AD Incident Response (Microsoft) | Sin cambios desde 2023 y depende de los módulos AzureAD y MSOnline, retirados |
| nsacyber/Windows-Secure-Host-Baseline | Sin cambios desde 2018. Usa Security Compliance Toolkit |
| nsacyber/Pass-the-Hash-Guidance y Event-Forwarding-Guidance | Sin cambios desde 2016 y 2019. LAPS y [auditoria-eventos.md](auditoria-eventos.md) los cubren |
| microsoft/New-KrbtgtKeys.ps1 | Desarrollo terminado, y falla con DC retirados que siguen en AD. Usa Reset-KrbTgt-Password |
| AzureADAssessment (Microsoft) | Sin cambios desde 2024. Usa Zero Trust Assessment |
| caOptics | Archivado. Usa `Test-EntraCoberturaCA.ps1` y Maester |
| ADInspect | Sin cambios desde 2022 y recomienda ejecutarlo como Domain Admin. Sus controles útiles ya están en los scripts de esta skill |
| AD-control-paths (ANSSI), zBang (CyberArk) | Sin cambios desde 2020 y 2022. BloodHound CE o Adalanche |
| Group3r | Su autor avisa de que no es una herramienta de auditoría. `Export-GPOAuditoria.ps1` |
| AD_Sec_Tools, AD-security-workshop, awesome-windows-domain-hardening | Sin cambios desde 2019 o 2020 y con consejos superados, como EMET |
| Deploy-Deception | Sin cambios desde 2019 y exige Domain Admin en un DC. Señuelos a mano: [respuesta-incidentes.md](respuesta-incidentes.md) |
| better-auth, Casbin, Ory Keto, Cerbos | Bibliotecas para programar autorización en una aplicación propia, no para administrar AD |
| MAAD-AF, Halberd, pass-the-passkey | Ofensivos |

**GitLab**: se revisaron los temas `active-directory`, `ldap`, `iam` y `sso`. No hay proyectos de AD con aceptación comparable: el más valorado del tema tiene una estrella. El único destacable es Canaille, en [alternativas-codigo-abierto.md](alternativas-codigo-abierto.md).

**Codeberg y Bitbucket**: FreeIPA trabaja en Codeberg; en Bitbucket no hay nada útil de AD. Detalle, y cómo integrar estas plataformas con Entra: [plataformas-codigo.md](plataformas-codigo.md).

## Scripts sueltos de LinkedIn, foros y vídeos

Buenos para ideas, malos para copiar. Se revisaron extractos públicos de LinkedIn el 2026-12-22: la mayoría repite las mismas diez consultas, con estos errores.

| Se ve a menudo | Qué falla | En su lugar |
|----------------|-----------|-------------|
| `Get-ADGroupMember "Domain Admins"` | El nombre cambia con el idioma (`Admins. del dominio`), omite el grupo principal y falla con miembros externos sin resolver | `Get-ADGruposPrivilegiados.ps1`, por SID |
| `Where-Object { $_.LastLogonDate -lt $fecha }` | Una fecha vacía también cumple: mete cuentas recién creadas o que nunca entraron | Separar "nunca" y exigir `whenCreated` antiguo |
| Inactivo a los 90 días exactos | `lastLogonTimestamp` se replica con hasta 14 días de retraso | Margen de 15 días o más |
| `Get-ADUser -Filter * \| Where-Object` | Trae todo el dominio al equipo | `-LDAPFilter` |
| Deshabilitar o borrar en la misma línea que busca | Sin lista revisada ni reversión | Informe, aprobación, `Invoke-ADRemediacion.ps1` |
| Script de altas y bajas "en 60 segundos" | Suele sumar accesos y no retirar los del puesto anterior | `Sync-IAMCicloVida.ps1`, que avisa en cada cambio de puesto |
| Leer LAPS y mostrar la contraseña en pantalla | Queda en la transcripción y en el registro de PowerShell | `Get-LapsADPassword`, sin `Write-Output` |
| `TrustedHosts = *` o `-ExecutionPolicy Bypass` | Rebaja la seguridad del equipo administrador | Kerberos y script firmado |
| Módulos `AzureAD` o `MSOnline` | Retirados | Microsoft Graph o Entra PowerShell |
| Permisos pedidos en el manifiesto tratados como concedidos | Son cosas distintas | `Get-EntraAplicacionesRiesgo.ps1` |

Antes de probar uno: busca el repositorio original y su licencia, léelo entero (sobre todo `Set-`, `Remove-`, `Invoke-WebRequest`, texto en Base64), comprueba la fecha y pruébalo en laboratorio. Los enlaces acortados `lnkd.in` ocultan el destino.

## Cuál usar

| Situación | Combinación |
|-----------|-------------|
| Primera auditoría de AD | Scripts de esta skill, después PingCastle y Locksmith |
| Revisión continua de Entra | Maester programado y `Export-IAMLineaBase.ps1` |
| Evidencia contra un marco | ScubaGear (CISA) o Zero Trust Assessment (Microsoft) |
| Delegaciones heredadas de años | `Get-ADDelegaciones.ps1`, después ADeleg |
| Documentación del entorno | AsBuiltReport |
| Qué permiso quitar primero | Adalanche o BloodHound CE, y corregir con [remediacion.md](remediacion.md) |
| Incidente en Entra o Microsoft 365 | Microsoft-Extractor-Suite para conservar evidencia antes de cambiar nada |
| Ensayar un cambio de Tier 0 | AutomatedLab |
| Practicar inventario sobre un dominio con ruido real | BadBlood, después BloodHound CE o los scripts de esta skill |
| Auditoría de contraseñas sobre un volcado ya autorizado | DSInternals para extraer, DPAT para las estadísticas de reutilización |
| Saber si los registros alcanzan para detectar | `audit-settings` de WELA, después [auditoria-eventos.md](auditoria-eventos.md) |
| Reconstruir cambios sin registros de seguridad | `Get-ADCronologiaCambios.ps1`; con más alcance, ADTimeline |
| Muchos `.evtx` y poco tiempo | Hayabusa o Chainsaw |
| IdP, IGA, PAM o PKI de código abierto; Linux | [alternativas-codigo-abierto.md](alternativas-codigo-abierto.md) |

Dos herramientas que discrepan no es un error: usan umbrales distintos. Verifica el dato de origen y registra el criterio propio. Las puntuaciones sirven para ver la tendencia, no para comparar organizaciones.

## Catálogos y formación

- [awesome-entra](https://github.com/merill/awesome-entra): enlaces de Entra.
- [awesome-iam](https://github.com/kdeldycke/awesome-iam): conceptos, protocolos y modelos de autorización.
- [Attack and Defense Playbook](https://github.com/Cloud-Architekt/AzureAD-Attack-Defense): escenarios de Entra con detección y mitigación.
- [Deployment-Plans](https://github.com/AzureAD/Deployment-Plans): plantillas de despliegue. Última actualización en 2023: contrastar con Learn.
