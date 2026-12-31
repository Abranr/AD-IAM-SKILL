# Las 14 funciones del rol IAM y cómo resolverlas

Punto de entrada cuando el usuario pide algo por función del puesto ("diseña la arquitectura", "evalúa esta app", "remedia esto"). Localiza la fila, abre la referencia, produce el entregable.

| # | Función | Referencia | Scripts y plantillas | Entregable |
|---|---------|------------|----------------------|------------|
| 1 | Diseñar y mantener la arquitectura IAM | [iam-arquitectura](iam-arquitectura.md), [arquitectura](arquitectura.md) | `Get-ADResumenDominio`, `Get-ADConfiguracionDominio`, `Get-IAMEstadoAgentes` | Diagrama, inventario de componentes, registro de decisiones |
| 2 | Estándares de autenticación, autorización, sesiones y privilegios | [iam-estandares](iam-estandares.md) | `assets/estandar-tecnico.md` | Estándar con requisitos verificables |
| 3 | Evaluar la integración de aplicaciones | [iam-arquitectura](iam-arquitectura.md) | `assets/evaluacion-integracion.md`, `Get-EntraAplicacionesRiesgo` | Evaluación con dictamen |
| 4 | Fortalecer el mínimo privilegio | [minimo-privilegio-pam](minimo-privilegio-pam.md) | `Get-ADGruposPrivilegiados`, `Get-ADDelegaciones`, `Get-EntraRolesPrivilegiados` | Lista priorizada de reducciones |
| 5 | Implementar y mantener IAM, AD, IGA, SSO y MFA | Según plataforma: [despliegue](despliegue-migracion.md), [hibrido](hibrido-entra.md), [entra-id](entra-id.md), [iga](iga-automatizacion.md) | Los de cada tema | Plan, configuración, evidencia de pruebas |
| 6 | Conectores, agentes, API e integraciones | [iga-automatizacion](iga-automatizacion.md) | `Get-IAMEstadoAgentes` | Inventario con salud, versión y propietario |
| 7 | Flujos automatizados de identidades | [iga-automatizacion](iga-automatizacion.md) | `Sync-IAMCicloVida`, `Invoke-IAMBaja` | Flujo de alta, cambio y baja con controles |
| 8 | Configuraciones conforme a estándares | [operacion-plataformas](operacion-plataformas.md) | `Export-IAMLineaBase`, `Get-EntraConfiguracionTenant` | Línea base e informe de desviaciones |
| 9 | Actualizaciones, mejoras y cambios | [operacion-plataformas](operacion-plataformas.md) | `assets/solicitud-cambio.md` | Solicitud de cambio, ejecución y cierre |
| 10 | Controles de autenticación y autorización según política | [iam-estandares](iam-estandares.md), [seguridad-tier0](seguridad-tier0.md) | `New-EntraCASoloInforme` | Matriz política, control y evidencia |
| 11 | MFA, acceso condicional y mínimo privilegio | [entra-id](entra-id.md), [catálogo de acceso condicional](acceso-condicional-catalogo.md) | `Get-EntraMfaRegistro`, `Test-EntraCoberturaCA`, `Get-EntraAccesoCondicional`, `New-EntraCASoloInforme` | Cobertura de MFA y directivas |
| 12 | Cuentas privilegiadas con PAM | [minimo-privilegio-pam](minimo-privilegio-pam.md) | `Get-ADGruposPrivilegiados`, `Get-EntraRolesPrivilegiados` | Inventario, incorporación a PAM y RACI |
| 13 | Identificar configuraciones inseguras | [controles-auditoria](controles-auditoria.md), [remediacion](remediacion.md), [auditoria-eventos](auditoria-eventos.md) | Todos los `Get-*` | `assets/registro-hallazgos.csv` completado |
| 14 | Proponer y ejecutar remediación | [remediacion](remediacion.md) | `Invoke-ADRemediacion` | Plan, cambio aprobado, verificación |

## Forma de trabajar

1. **Identificar**: qué función es, qué sistema y si se pide diseño, lectura o cambio.
2. **Leer antes de opinar**: usa los scripts de lectura o pide su salida. Sin datos del entorno, marca los supuestos.
3. **Producir el entregable**, no una explicación de cómo hacerlo.
4. **Cambios**: aplica la compuerta de [operacion-plataformas.md](operacion-plataformas.md). Ningún script de cambio se ejecuta sin autorización del usuario para ese cambio.
5. **Cerrar** con verificación, reversión y lo que quedó pendiente.

## Límites que hay que decir

- La skill aporta método, plantillas y scripts. Ejecutar exige que la sesión tenga acceso al entorno y permisos; si no, se entregan los comandos para que los lance el usuario.
- La cobertura profunda es Microsoft: AD, AD CS, AD FS, Entra ID y su gobierno. Para otras plataformas (SailPoint, Okta, CyberArk, BeyondTrust, Delinea, Ping, Saviynt) aplican el método, las plantillas y una tabla de vocabulario, pero sus pasos concretos se consultan en la documentación del fabricante, no de memoria.
- Aceptar un riesgo, aprobar un acceso o cambiar una política es decisión de su propietario.
