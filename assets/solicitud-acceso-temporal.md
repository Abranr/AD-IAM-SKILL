# Solicitud de acceso privilegiado temporal (PIM / JIT): {{rol o grupo}}

**Solicitante:** {{nombre}}  **Fecha de solicitud:** {{fecha}}  **Rol/grupo solicitado:** {{ej. Domain Admins, rol de Entra}}
**Duración solicitada:** {{horas; debe tener fin, nunca "indefinido"}}  **Aprobador:** {{dueño del rol}}

## Justificación

{{Tarea específica que requiere el privilegio. "Por si acaso" o "para tener acceso completo" no es justificación válida.}}

| Campo | Valor |
|-------|-------|
| Tarea concreta a realizar | |
| Ticket o cambio relacionado | |
| ¿Se puede hacer con un rol más acotado? | {{Sí: cuál \| No: por qué}} |
| Horario en que se usará | |

## Aprobación

- **Aprobador:** {{nombre, cargo — debe ser el dueño del rol, no el propio solicitante}}
- **MFA requerido para activar:** {{Sí}}
- **Notificación al aprobar:** {{canal — el aprobador debe enterarse en el momento, no después}}

## Activación y expiración

| Evento | Fecha y hora | Verificado |
|--------|---------------|------------|
| Activación | | |
| Expiración programada | | |
| Expiración real (si se cerró antes o se extendió) | | |

## Uso durante la ventana

{{Registro breve de qué se hizo con el privilegio, o referencia al ticket de cambio ejecutado. Si la ventana expiró sin uso registrado, anotarlo — puede indicar que el acceso no era necesario.}}

## Cierre

- **¿El privilegio se retiró automáticamente al expirar?** {{Sí | No: investigar por qué}}
- **¿Quedó algún acceso derivado activo** (sesión, token, ticket Kerberos con TGT de larga duración)? {{revisar}}

---

*Para acceso elevado de duración acotada (PIM de Entra ID, delegación temporal en AD, "rotación" de pertenencia a un grupo Tier 0). El objetivo es que ningún privilegio alto quede activo más tiempo del que la tarea realmente necesitó. Complementa [revision-acceso-privilegiado.md](revision-acceso-privilegiado.md), que certifica el acceso permanente.*
