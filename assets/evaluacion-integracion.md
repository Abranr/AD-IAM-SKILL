# Evaluación de integración IAM: {{aplicación}}

**Fecha:** {{fecha}}  **Evaluador:** {{nombre}}  **Propietario de negocio:** {{nombre}}  **Dictamen:** {{Aprobada | Con condiciones | Rechazada}}

## Resumen

{{Tres líneas: qué es, cómo se integra, dictamen y motivo.}}

## Datos de la aplicación

| Campo | Valor |
|-------|-------|
| Proveedor y tipo (SaaS, local, propia) | |
| Usuarios y perfiles | |
| Clasificación de los datos | |
| Criticidad y ventana de indisponibilidad | |
| Entornos (pruebas, producción) | |

## Requisitos

Estado: Cumple, No cumple, No aplica, Sin evidencia. "Sin evidencia" cuenta como no cumple.

| # | Requisito | Obligatorio | Estado | Evidencia |
|---|-----------|-------------|--------|-----------|
| 1 | SSO con OIDC o SAML | Sí | | |
| 2 | MFA aplicado por el proveedor de identidad | Sí | | |
| 3 | No almacena contraseñas corporativas | Eliminatorio | | |
| 4 | Identificador de usuario inmutable | Sí | | |
| 5 | Alta y baja automáticas (SCIM u otro) | Según criticidad | | |
| 6 | La baja corta el acceso; tiempo medido | Eliminatorio | | |
| 7 | Roles asignables desde grupos | Sí | | |
| 8 | Duración de sesión configurable y cierre efectivo | Sí | | |
| 9 | Mínimo privilegio en permisos y cuentas de servicio | Sí | | |
| 10 | No requiere privilegios de Tier 0 | Eliminatorio | | |
| 11 | Credenciales con caducidad y rotación | Sí | | |
| 12 | Registros de acceso exportables | Eliminatorio | | |
| 13 | Administradores de la aplicación bajo PAM | Según criticidad | | |
| 14 | Acceso de emergencia documentado | Según criticidad | | |

## Diseño propuesto

- **Autenticación:** {{protocolo, atributos, certificado y caducidad}}
- **Autorización:** {{grupos, roles, quién aprueba}}
- **Aprovisionamiento:** {{vía, atributos, frecuencia}}
- **Acceso condicional:** {{directivas}}

## Riesgos y condiciones

| Riesgo | Nivel | Condición o compensación | Responsable | Fecha |
|--------|-------|--------------------------|-------------|-------|

## Pruebas de aceptación

- [ ] Alta y primer inicio de sesión
- [ ] Usuario sin asignar: acceso denegado
- [ ] MFA exigido
- [ ] Cambio de rol: gana lo nuevo y pierde lo anterior
- [ ] Baja con sesión abierta: tiempo hasta perder acceso {{minutos}}
- [ ] Renovación del certificado o secreto
- [ ] Registros recibidos en el SIEM

*Para decidir, antes de conectar una aplicación nueva, si cumple lo mínimo exigible en autenticación, aprovisionamiento y trazabilidad. "Aprobada con condiciones" exige registrar esas condiciones en la tabla de riesgos con responsable y fecha, no solo mencionarlas. Una vez aprobada, el alta de usuarios en ella sigue [alta-baja-usuario.md](alta-baja-usuario.md); si más adelante necesita cambios de configuración en producción, usar [solicitud-cambio.md](solicitud-cambio.md).*
