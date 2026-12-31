# Operación: línea base, cambios y actualizaciones

Funciones 8 y 9.

## Compuerta para cualquier cambio

No ejecutes un cambio hasta poder responder a todo. Si falta algo, entrega el plan y pide lo que falta.

- [ ] **Qué**: objeto exacto (DN, SID o Id), valor actual y valor nuevo.
- [ ] **Autorización** del usuario para este cambio, y número de cambio si la organización lo exige.
- [ ] **Impacto**: a quién afecta y cómo se notaría.
- [ ] **Estado previo guardado**.
- [ ] **Reversión** escrita y probada, o aviso de que es irreversible.
- [ ] **Piloto** antes que producción.
- [ ] **Verificación** definida de antemano.
- [ ] **Acceso de emergencia** comprobado si se toca autenticación.

Los scripts de cambio admiten `-WhatIf`: lánzalos así primero y muestra el resultado.

Irreversibles o de alto impacto, siempre como cambio aparte: esquema, niveles funcionales, papelera, característica PAM, `sIDHistory`, krbtgt, toma de FSMO, estado final de DFSR, borrado de una CA.

## Línea base y desviación

```powershell
.\Export-IAMLineaBase.ps1 -Salida .\base-2026-12.json -IncluirEntra
.\Export-IAMLineaBase.ps1 -Salida .\hoy.json -IncluirEntra -Comparar .\base-2026-12.json
```

| Resultado | Acción |
|-----------|--------|
| Cambio con ticket | Actualizar la línea base |
| Cambio sin ticket | Averiguar autor (4662, 5136, registro de auditoría) y tratarlo como incidente si toca Tier 0 |
| Falta un control | Restaurar mediante cambio |

El archivo describe la seguridad del entorno: guárdalo con acceso restringido y versiones. No modifiques la línea base para que el informe salga limpio.

Complementos: Policy Analyzer y Security Compliance Toolkit para GPO; Secure Score y Defender for Identity para postura.

## Calendario de mantenimiento

| Frecuencia | Tareas |
|------------|--------|
| Diaria | Replicación, sincronización, agentes, alertas de emergencia y de Tier 0 |
| Semanal | Cambios en grupos privilegiados y acceso condicional, eventos de PIM |
| Mensual | Parches de DC, CA y servidores de sincronización; versiones de agentes; línea base; rotación de `AZUREADSSOACC$` si se usa Seamless SSO |
| Trimestral | Revisión de privilegios, prueba de cuentas de emergencia, certificados y secretos por vencer |
| Semestral | krbtgt según política, restauración de AD, estándares |
| Anual | Simulacro de recuperación del bosque, arquitectura, contratos y licencias |

## Actualizar plataformas

| Plataforma | Método seguro | Reversión |
|------------|---------------|-----------|
| Controlador de dominio | Agregar DC nuevo, no actualizar in situ | Degradar el nuevo |
| Connect Sync | Migración con staging | Volver a activar el servidor anterior |
| Agentes con varias instancias | Uno por vez, verificando entre ellos | Instalador anterior |
| ECMA Host | Copiar la configuración, agente pasivo | Reasignar el agente |
| Entidad de certificación | Copia de base, clave y registro antes | Restaurar en el mismo nombre |
| Acceso condicional | Solo informe, piloto, producción | Exportación previa o Backup and Recovery |

### Connect Sync con staging

1. Exportar la configuración del servidor activo y compararla con la de staging.
2. Actualizar **staging** e importar y sincronizar por completo.
3. Revisar las exportaciones pendientes: `csexport "<conector>" %temp%\export.xml /f:x`, desde `%ProgramFiles%\Microsoft Azure AD Sync\bin`.
4. Pasar el activo a staging y **después** activar el nuevo. Nunca dos activos.
5. Vigilar varios ciclos y actualizar el otro.
6. Al retirar un servidor, desinstala el producto: uno antiguo que vuelve a encenderse sobrescribe datos.

Agentes de aprovisionamiento, a la fecha de consulta: 1.1.2509.0 (2026-11-23) es la versión más reciente publicada, con mejoras de seguridad (consultado el 2026-12-22). La anterior corrige un fallo de instalación en Windows Server en otros idiomas.

## Recuperar configuración de Entra ID

| Situación | Vía |
|-----------|-----|
| Objeto borrado hace menos de 30 días | Eliminación temporal: restaurar |
| Cambio erróneo en usuario, grupo, aplicación o acceso condicional | Microsoft Entra Backup and Recovery: copia diaria, 7 días con P1 o P2, hasta 30 en Premium (vista previa) |
| Tipo no admitido o más antiguo | Exportación propia |
| Borrado definitivo | Recrear: el Id cambia y hay que rehacer referencias |

La copia no incluye métodos de autenticación de usuarios ni secretos de aplicaciones. Compara con el informe de diferencias antes de recuperar.

## Cerrar un cambio

Resultado de la verificación, evidencia antes y después, desviaciones del plan, inventario y línea base actualizados, y fecha de la siguiente revisión.

## Fuentes

- https://learn.microsoft.com/entra/identity/hybrid/connect/how-to-upgrade-previous-version
- https://learn.microsoft.com/entra/identity/hybrid/connect/how-to-connect-sync-staging-server
- https://learn.microsoft.com/entra/backup/overview
- https://learn.microsoft.com/entra/identity/app-provisioning/provisioning-agent-release-version-history
