# Excepción de política o estándar: {{título}}

**Número:** {{id}}  **Solicitante:** {{nombre, área}}  **Estándar del que se exceptúa:** {{código, ver estandar-tecnico.md}}
**Vigencia de la excepción:** {{fecha inicio – fecha fin; una excepción sin fecha de fin es permanente de facto}}
**Aprobado por:** {{dueño del riesgo, cargo}}

## Qué no se puede cumplir y por qué

{{Describir el requisito puntual del estándar que no se cumple y la razón técnica o de negocio — aplicación legada, proveedor que no soporta el control, costo de remediación.}}

## Alcance de la excepción

| Campo | Valor |
|-------|-------|
| Objetos o sistemas afectados | |
| Cuentas o grupos involucrados | |
| ¿Aplica a todo el entorno o a un subconjunto? | |

## Riesgo aceptado

{{Qué podría pasar si se explota la condición que la excepción permite. Sin eufemismos: si la excepción es "cuenta de servicio con PASSWD_NOTREQD", decir que su contraseña puede estar vacía o ser trivial.}}

## Controles compensatorios

| Control | Cómo mitiga el riesgo | Responsable |
|---------|------------------------|-------------|

## Revisión y cierre

- **Fecha de próxima revisión obligatoria:** {{fecha; no puede exceder 12 meses}}
- **Condición de cierre** (qué debe pasar para que la excepción ya no sea necesaria): {{ej. migración de la aplicación, fin de contrato}}
- **Si la excepción vence sin renovarse:** {{el control compensatorio no basta por sí solo — el estándar vuelve a aplicar y el hallazgo pasa a registro de hallazgos}}

---

*Para cuando un estándar técnico no se puede cumplir de inmediato y el riesgo se acepta formalmente en lugar de ignorarlo en silencio. Distinta de [solicitud-cambio.md](solicitud-cambio.md): esa autoriza un cambio puntual; esta documenta un incumplimiento continuo y quién lo asumió.*
