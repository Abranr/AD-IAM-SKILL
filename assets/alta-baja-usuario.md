# Solicitud de alta / cambio / baja de identidad: {{nombre del colaborador}}

**Tipo:** {{Alta (joiner) | Cambio de puesto (mover) | Baja (leaver)}}  **Fecha efectiva:** {{fecha}}
**Solicitante:** {{gerente o RR. HH.}}  **Ejecutor:** {{analista IAM}}  **Urgente:** {{Sí: motivo | No}}

## Datos de la identidad

| Campo | Valor |
|-------|-------|
| Nombre completo | |
| Puesto y área | |
| Gerente / propietario de negocio | |
| Fecha de ingreso / cambio / salida | |
| Ubicación y modalidad (presencial, remoto) | |
| ¿Tiene cuenta previa (reingreso)? | |

## Alta (joiner)

- **Grupos a asignar:** {{según rol, nunca "igual a fulano" sin revisar}}
- **Licencias de Entra ID / Microsoft 365:** {{lista}}
- **Aplicaciones con SSO:** {{lista}}
- **Equipo y MFA:** {{método de registro}}
- **Fecha de expiración de la cuenta** (si aplica, contratistas): {{fecha}}

## Cambio de puesto (mover)

- **Grupos a retirar:** {{lista — el privilegio del puesto anterior no debe arrastrarse}}
- **Grupos a asignar:** {{lista}}
- **Revisar:** delegaciones directas sobre objetos, acceso a buzones compartidos, pertenencia a grupos de aplicación del área anterior

## Baja (leaver)

- **Fecha de corte de acceso:** {{inmediata | fin de jornada | fecha pactada}}
- **Deshabilitar cuenta** (no eliminar de inmediato): {{fecha y hora}}
- **Revocar sesiones activas y tokens** (Entra ID: `Revoke-MgUserSignInSession` o equivalente): {{hecho}}
- **Remover de todos los grupos y roles privilegiados:** {{hecho}}
- **Reasignar buzón, OneDrive, propiedad de recursos:** {{a quién}}
- **Desactivar MFA/dispositivos registrados:** {{hecho}}
- **Fecha de eliminación definitiva** (tras retención de la política): {{fecha}}
- **Motivo de salida** (voluntaria, involuntaria): {{si involuntaria, coordinar con RR. HH. y Seguridad el momento exacto de corte}}

## Verificación de cierre

| Paso | Verificado por | Fecha |
|------|------------------|-------|
| Acceso aplicado/retirado según lo solicitado | | |
| Sin grupos privilegiados remanentes (baja) | | |
| Evidencia archivada | | |

---

*Cubre el ciclo joiner-mover-leaver (JML). Para una baja por incidente de seguridad, activar además el proceso de [respuesta-incidentes.md](../references/respuesta-incidentes.md) y no esperar este formulario para cortar el acceso.*
