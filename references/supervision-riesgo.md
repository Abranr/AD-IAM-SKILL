# Entra ID Protection y supervisión

Para interpretar riesgo, decidir la respuesta y conservar los registros que hará falta mirar. Verificado en Learn el 2026-12-22.

## Riesgo de usuario y de inicio de sesión

- **Inicio de sesión**: probabilidad de que *esa* autenticación no sea del titular. Respuesta: MFA.
- **Usuario**: probabilidad de que la *cuenta* esté comprometida. Respuesta: cambio seguro de contraseña o bloqueo, y revocar sesiones.

En tiempo real puede bloquearse antes de entrar; sin conexión aparece **después**, a veces horas: la sesión ya existe y hay que revocarla.

## Detecciones que más pesan

| Detección | `riskEventType` | Tipo | Licencia | Primera pregunta |
|-----------|-----------------|------|----------|------------------|
| Credenciales filtradas | `leakedCredentials` | Usuario, sin conexión | Todas | ¿Usa la misma en AD? Exige sincronizar hashes |
| Token anómalo | `anomalousToken` | Ambos | P2 | ¿IP y dispositivo nuevos? |
| Atacante en el medio | `attackerinTheMiddle` | Usuario | P2 | Tratar como compromiso: revocar ya |
| Intento de acceso al PRT | `attemptedPrtAccess` | Usuario | P2 | Aislar el equipo |
| Rociado de contraseñas | `passwordSpray` | Inicio | P2 | ¿Acertaron alguna? |
| IP de actor confirmado | `nationStateIP` | Inicio, tiempo real | P2 | Incidente |
| Reglas de buzón sospechosas | `mcasSuspiciousInboxManipulationRules` | Inicio | P2 | Fraude por correo |
| MFA aprobada en contexto sospechoso | `authenticatorPhishing` | Inicio, tiempo real | P2 | Llamar al usuario por otro canal |
| Credencial añadida de forma sospechosa | `suspiciousCredentialAddition` | Usuario | P2 | ¿Quién registró ese método? |
| Usuario denunció actividad | `userReportedSuspiciousActivity` | Usuario | P2 | Confirmar y restablecer |
| Confirmado por un administrador | `adminConfirmedUserCompromised` | Inicio | Todas | — |
| Viaje atípico o imposible | `unlikelyTravel`, `mcasImpossibleTravel` | Inicio | P2 | ¿VPN o móvil? Mucho falso positivo |
| Propiedades desconocidas | `unfamiliarFeatures` | Inicio | P2 | Contexto, no prueba |

Sin P2, muchas llegan como `generic` (*riesgo adicional detectado*), sin detalle.

## Responder

| Riesgo | Directiva | Notas |
|--------|-----------|-------|
| Inicio medio o alto | MFA | El usuario se desbloquea solo |
| Usuario alto | Remediación del riesgo o cambio seguro de contraseña | Requiere MFA ya registrada y, en híbrido, escritura diferida |
| Administradores, cualquier riesgo | Bloquear | Que lo resuelva una persona |
| Identidad de aplicación | Bloquear | Licencia Workload Identities Premium |

Las directivas heredadas de ID Protection se retiraron: todo va en [acceso condicional](acceso-condicional-catalogo.md).

Investigar: 1) ¿lo reconoce el usuario, por teléfono?; 2) inicios de 7 días antes y después; 3) métodos MFA, reglas de buzón, aplicaciones consentidas y dispositivos nuevos; 4) decidir:

- **Confirmar comprometido**: sube a alto y dispara las directivas.
- **Descartar**: solo con explicación. Enseña al sistema.
- Restablecer la contraseña sin revocar sesiones **no basta**.

## Conservación

| Registro | Free | P1 | P2 |
|----------|------|----|----|
| Auditoría | 7 días | 30 | 30 |
| Inicios de sesión | 7 días | 30 | 30 |
| Inicios con riesgo | 7 días | 30 | 90 |
| Usuarios con riesgo | Sin límite | Sin límite | Sin límite |
| Actividad de Microsoft Graph | No hay | **No se guarda** si no se exporta | Igual |

Cambiar de licencia no recupera lo caducado. La mayoría de intrusiones se descubren más tarde que esos plazos: exporta **ahora**, no durante el incidente.

### Qué exportar

Entra ID > Configuración de diagnóstico: `AuditLogs`, `SignInLogs`, `NonInteractiveUserSignInLogs`, `ServicePrincipalSignInLogs`, `ManagedIdentitySignInLogs`, `ProvisioningLogs`, `RiskyUsers`, `UserRiskEvents`, `MicrosoftGraphActivityLogs`.

- Los no interactivos y los de Graph son los más voluminosos: mide una semana antes de elegir plan.
- Mínimo razonable: 90 días consultables y 12 meses archivados; confirma lo que exija tu normativa.
- Protege el destino: quien pueda borrar el área de trabajo borra la evidencia.

## Qué alertar primero

1. Inicio de sesión de una cuenta de emergencia.
2. Asignación de Global Administrator o Privileged Role Administrator, y elevación en Azure.
3. Cambio en acceso condicional, métodos de autenticación o acceso entre organizaciones.
4. Credencial nueva en una aplicación o federación de dominio modificada.
5. Consentimiento de administrador a una aplicación.
6. Configuración de diagnóstico eliminada.
7. Sincronización detenida más de 3 horas.
8. Certificado o secreto a menos de 30 días.

Consultas KQL: [entra-id](entra-id.md) y [respuesta-incidentes](respuesta-incidentes.md).

## Rutina

| Frecuencia | Revisar |
|------------|---------|
| Diaria | Usuarios en riesgo alto, alertas, sincronización |
| Semanal | Riesgo medio, recomendaciones de Entra, aprovisionamiento con error |
| Mensual | Puntuación de identidad, aplicaciones sin uso, métodos MFA débiles |
| Trimestral | Roles, invitados, exclusiones de acceso condicional, prueba de emergencia |

## Fuentes

- [Detecciones de riesgo](https://learn.microsoft.com/entra/id-protection/concept-identity-protection-risks)
- [Conservación de registros](https://learn.microsoft.com/entra/identity/monitoring-health/reference-reports-data-retention)
