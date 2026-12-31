# Revisión de acceso privilegiado: {{grupo o rol}}

**Fecha:** {{fecha}}  **Revisor:** {{nombre, dueño del grupo/rol}}  **Periodicidad:** {{trimestral | semestral}}
**Alcance:** {{Domain Admins | Enterprise Admins | rol de Entra | grupo de aplicación}}  **Próxima revisión:** {{fecha}}

## Resumen

{{Cuántos miembros tenía al inicio, cuántos se revocaron, cuántos quedan y si algo quedó pendiente.}}

## Miembros actuales

| Cuenta | Tipo (usuario, servicio, invitado) | Justificación de negocio | ¿Sigue siendo necesario? | Decisión | Propietario que certifica |
|--------|--------------------------------------|---------------------------|---------------------------|----------|----------------------------|
| | | | {{Sí\|No\|No sabe}} | {{Mantener\|Revocar\|Reducir alcance}} | |

## Hallazgos durante la revisión

- **Cuentas sin dueño identificable:** {{lista; tratar como candidatas a revocación}}
- **Cuentas inactivas con privilegio:** {{lista, días sin inicio de sesión}}
- **Membresía anidada no evidente** (grupo dentro de grupo que otorga el privilegio): {{detalle}}
- **Cuentas de servicio con privilegio permanente que podrían usar PIM/JIT o gMSA:** {{lista}}

## Acciones

| Cuenta | Acción | Responsable de ejecutar | Plazo | Verificado |
|--------|--------|--------------------------|-------|------------|

## Evidencia

{{Exportación de membresía (antes/después), captura de la certificación, o referencia al CSV de salida de Get-ADDelegaciones.ps1 / Get-EntraRolesPrivilegiados.ps1.}}

---

*Para certificar periódicamente quién debe seguir en un grupo o rol privilegiado (Tier 0, roles de Entra, grupos de aplicación críticos). Una revisión sin decisión registrada por cada miembro no cuenta como completada. Ver [descriptores-acl.md](../references/descriptores-acl.md) y [funciones-iam.md](../references/funciones-iam.md) para el inventario de origen.*
