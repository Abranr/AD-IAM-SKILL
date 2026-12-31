# Informe de incidente de identidad: {{título}}

**Número:** {{id}}  **Clasificación:** {{Bajo | Medio | Alto | Crítico}}  **Estado:** {{En curso | Contenido | Erradicado | Cerrado}}
**Detectado:** {{fecha y hora}}  **Contenido:** {{fecha y hora}}  **Cerrado:** {{fecha y hora}}
**Líder del incidente:** {{nombre}}  **¿Llegó a Tier 0?** {{Sí | No | Bajo investigación}}

## Resumen

{{Tres a cinco líneas: qué pasó, cómo se detectó, alcance e impacto conocido hasta ahora. Si el informe es preliminar, decirlo.}}

## Cronología

| Fecha y hora | Evento | Fuente / evidencia |
|---------------|--------|----------------------|
| | Primer indicio | |
| | Detección | |
| | Inicio de contención | |
| | Contención completa | |
| | Inicio de erradicación | |
| | Recuperación | |

## Indicadores observados

{{Qué se vio y dónde — referenciar la tabla de indicios de [respuesta-incidentes.md](../references/respuesta-incidentes.md): IDs de evento, cuentas, equipos, horas. No especular más allá de la evidencia.}}

| Indicio | Evento/registro | Cuenta u objeto | ¿Confirmado o posible falso positivo? |
|---------|-------------------|-------------------|------------------------------------------|

## Alcance e impacto

| Campo | Valor |
|-------|-------|
| Cuentas comprometidas o sospechosas | |
| Equipos involucrados | |
| ¿Credenciales con alcance de dominio expuestas (krbtgt, DA)? | |
| Datos o sistemas afectados | |
| Usuarios u operación impactados | |

## Contención y erradicación

{{Acciones tomadas en orden: aislar, rotar credenciales, revocar sesiones/tokens, eliminar persistencia. Indicar si se rotó krbtgt dos veces y con qué intervalo.}}

| Acción | Responsable | Fecha y hora | Verificado |
|--------|-------------|---------------|------------|

## Causa raíz

{{Cómo entró el atacante o cómo ocurrió el evento — vector inicial, control que falló o no existía.}}

## Lecciones y acciones de seguimiento

| Acción | Tipo (control técnico, proceso, capacitación) | Responsable | Plazo |
|--------|--------------------------------------------------|-------------|-------|

## Notificaciones

{{A quién se notificó y cuándo — gerencia, cumplimiento, autoridad regulatoria si aplica. No especular sobre obligaciones legales; confirmar con el área correspondiente.}}

---

*Para documentar un incidente de identidad ya detectado, desde la contención hasta el cierre. El proceso de reconocer y contener está en [respuesta-incidentes.md](../references/respuesta-incidentes.md); esta plantilla registra lo que efectivamente ocurrió y se hizo, para auditoría y lecciones aprendidas.*
