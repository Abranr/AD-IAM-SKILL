# Informe ejecutivo de auditoría: {{AD on-prem | Entra ID | ambos}}

**Fecha:** {{fecha}}  **Auditor:** {{nombre}}  **Alcance:** {{dominio(s), tenant, OUs o workloads cubiertos}}
**Periodo cubierto:** {{desde – hasta}}  **Puntaje de riesgo:** {{0–100 o Bajo | Medio | Alto | Crítico}}

## Resumen ejecutivo

{{Tres a cinco líneas, en lenguaje no técnico: qué se auditó, el hallazgo más relevante, y si el riesgo global subió, bajó o se mantuvo desde la última auditoría.}}

## Alcance y método

| Campo | Valor |
|-------|-------|
| Sistemas en alcance | {{dominio, bosque, tenant Entra, aplicaciones federadas}} |
| Fuera de alcance | {{explicar por qué}} |
| Herramientas usadas | {{script(s) de esta skill, PingCastle, otro}} |
| Tipo de acceso | {{Solo lectura | con cambios autorizados}} |
| Limitaciones | {{DCs no accesibles, módulos RSAT faltantes, ventana de tiempo}} |

## Hallazgos priorizados

| Id | Hallazgo | Severidad | Categoría | Objetos afectados | MITRE ATT&CK | Recomendación | Propietario | Plazo |
|----|----------|-----------|-----------|--------------------|--------------|----------------|--------------|-------|
| | | {{Crítica\|Alta\|Media\|Baja}} | | | | | | |

*Detalle completo de cada hallazgo, evidencia y objetos individuales: ver [registro-hallazgos.csv](registro-hallazgos.csv) o la salida CSV del script.*

## Comparación con la auditoría anterior

| Métrica | Auditoría anterior | Esta auditoría | Tendencia |
|---------|--------------------|-----------------|-----------|
| Puntaje de riesgo | | | |
| Hallazgos críticos/altos abiertos | | | |
| Hallazgos cerrados desde la última revisión | | | |
| Hallazgos nuevos | | | |

{{Si es la primera auditoría, indicarlo y omitir la comparación.}}

## Plan de remediación

| Prioridad | Acción | Responsable | Fecha compromiso | Dependencias | Estado |
|-----------|--------|-------------|-------------------|--------------|--------|

## Riesgos aceptados o diferidos

{{Hallazgos que la organización decide no remediar de inmediato, con justificación del propietario de negocio y fecha de reevaluación. Un hallazgo diferido no desaparece del registro.}}

## Próxima auditoría

**Fecha programada:** {{fecha}}  **Alcance previsto:** {{igual | ampliado a __}}

---

*Plantilla para documentar manualmente los resultados de una auditoría periódica de AD/Entra ID para audiencia gerencial. El informe HTML autónomo que genera `Invoke-ADHardeningAudit.ps1` (ver [auditoria-hardening.md](../references/auditoria-hardening.md)) cubre el detalle técnico; esta plantilla resume esos hallazgos — y los de cualquier otra fuente (PingCastle, revisión manual, Entra ID Protection) — en un solo informe trazable en el tiempo.*
