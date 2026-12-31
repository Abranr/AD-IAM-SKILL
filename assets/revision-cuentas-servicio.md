# Revisión de cuentas de servicio: {{periodo}}

**Fecha:** {{fecha}}  **Revisor:** {{nombre}}  **Alcance:** {{todas las cuentas de servicio y gMSA/dMSA del dominio/tenant}}
**Próxima revisión:** {{fecha}}

## Inventario

| Cuenta | Tipo (gMSA, dMSA, usuario de servicio, cuenta de aplicación en Entra) | Propietario / aplicación que la usa | Dueño de negocio | Rotación de contraseña | Último uso |
|--------|------------------------------------------------------------------------|----------------------------------------|-------------------|--------------------------|-------------|

## Hallazgos comunes a verificar

- **Cuentas de usuario de servicio que podrían migrar a gMSA/dMSA:** {{lista — ver sysinternals-ad.md / referencia a delegación}}
- **SPN duplicados o huérfanos** (aplicación desinstalada, cuenta sigue activa): {{lista}}
- **`PASSWD_NOTREQD` o contraseña que nunca expira sin justificación documentada:** {{lista}}
- **Cuentas Kerberoasteables** (SPN + cifrado RC4, sin AES forzado): {{lista; ver [kerberos-cuentas-servicio.md](../references/kerberos-cuentas-servicio.md)}}
- **Permisos excesivos** (la cuenta de servicio tiene más de lo que su aplicación necesita): {{lista}}
- **Sin dueño identificable:** {{tratar como candidata a deshabilitar tras confirmar que nada depende de ella}}

## Decisiones

| Cuenta | Decisión | Responsable | Plazo |
|--------|----------|-------------|-------|
| | {{Mantener\|Migrar a gMSA\|Rotar contraseña\|Deshabilitar\|Eliminar}} | | |

## Evidencia

{{Exportación del inventario anterior y actual para comparar, o referencia al script usado para generarlo.}}

---

*Las cuentas de servicio rara vez se revisan porque no tienen un gerente que pida su baja al salir de la empresa — por eso acumulan privilegio y quedan huérfanas. Revisar con la misma disciplina que las cuentas humanas.*
