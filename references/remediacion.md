# Vulnerabilidades de identidad: detectar, priorizar y remediar

Funciones 13 y 14. Enfoque defensivo: se demuestra la condición leyendo configuración, no explotándola.

## Prioridad

| Nivel | Criterio | Plazo propuesto |
|-------|----------|-----------------|
| Crítica | Cualquier usuario autenticado puede llegar a Tier 0, o hay indicio de abuso | 24 a 72 horas |
| Alta | Un paso intermedio hasta Tier 0, o credencial privilegiada expuesta | 15 días |
| Media | Requiere acceso previo o afecta a Tier 1 | 60 días |
| Baja | Higiene | Siguiente ciclo |

Ajusta por exposición real: una cuenta deshabilitada baja; una privilegiada con SPN y contraseña antigua sube. Los plazos son una propuesta, manda la política.

Si hay señales de abuso (DCSync desde un equipo que no es DC, altas inesperadas en Tier 0), **no remedies en silencio**: preserva registros y activa la respuesta a incidentes: [respuesta-incidentes.md](respuesta-incidentes.md).

## Catálogo

| Condición | Detectar | Corregir | Riesgo del arreglo |
|-----------|----------|----------|--------------------|
| Contraseña no requerida | `Get-ADCuentasRiesgo` | Quitar la marca y cambiar la contraseña | Bajo |
| Cifrado reversible | Igual | Quitar la marca **y** cambiar la contraseña: la almacenada sigue siendo recuperable | CHAP o Digest antiguos |
| Sin preautenticación | Igual | Quitar la marca y cambiar la contraseña | Clientes Kerberos antiguos |
| Solo DES | Igual | Quitar la marca y cambiar la contraseña | Aplicación heredada |
| Usuario con SPN | Igual | Migrar a gMSA; mientras tanto, 25 caracteres y AES | Corte del servicio |
| Delegación sin restricciones | Igual | Restringida o basada en recursos | Aplicaciones de varios saltos |
| Inactivas | Igual | Deshabilitar, esperar 30 días, borrar | Uso estacional |
| `sIDHistory` | Igual | Traducir permisos y quitar: **no se puede restaurar** a mano | Pérdida de acceso |
| Contraseña en `description` o `info` | Igual | Cambiar la contraseña, después limpiar el campo | Bajo |
| `cpassword` en SYSVOL | `Export-GPOAuditoria` | Cambiar la contraseña y eliminar el elemento | GPO que lo usa |
| Exceso de privilegiados | `Get-ADGruposPrivilegiados` | [minimo-privilegio-pam.md](minimo-privilegio-pam.md) | Pérdida de función |
| Permisos de DCSync | `Get-ADPermisosDCSync` | Quitar los dos permisos de replicación | Entra Connect con PHS |
| Delegación excesiva en OU | `Get-ADDelegaciones` | Sustituir por permiso concreto | Procesos de soporte |
| Cuota de equipos en 10 | `Export-IAMLineaBase` | Ponerla en 0 y delegar la unión | Altas de equipos |
| Dependencia de RC4 | `Get-ADKerberosRC4` | [kerberos-cuentas-servicio.md](kerberos-cuentas-servicio.md) | Keytabs, dispositivos |
| Plantillas ESC | `Get-ADCSPlantillasRiesgo` | [adcs-adfs-adlds.md](adcs-adfs-adlds.md) | Inscripción automática |
| LDAP sin firmar, NTLM | Eventos | [seguridad-tier0.md](seguridad-tier0.md) | Aplicaciones antiguas |
| UPN sin sufijo igual a otra cuenta | `Get-ADObjetosAnomalos` | Tratar como incidente; parchear DC (abril de 2026) y limitar quién escribe `userPrincipalName` | Portales que editan el UPN |
| SPN duplicado o con caracteres invisibles | `Get-ADObjetosAnomalos` | Parchear DC (marzo de 2026) y retirar el falso | Servicio que use ese SPN |
| `dSHeuristics` debilitado | `Get-ADConfiguracionDominio` | Corregir solo ese carácter, conservar el resto | Todo el bosque: aplicaciones con LDAP anónimo |
| Everyone o Anonymous en Pre-Windows 2000 | `Get-ADConfiguracionDominio` | Retirarlos; Authenticated Users, después y con pruebas | Aplicaciones que leen `memberOf` |
| Script de inicio editable o con credenciales | `Get-ADScriptsInicioSesion` | Corregir ACL, rotar la credencial, sustituir por GPO | Unidades e impresoras asignadas |
| Print Spooler en DC | `Get-Service Spooler` | Deshabilitar en DC | Depuración de colas de impresión |
| Administrador sin MFA fuerte | `Get-EntraMfaRegistro` | Registrar passkey y exigirla | Bloqueo si no se registra antes |
| Flujo de código de dispositivo abierto | `Test-EntraCoberturaCA` | Bloquear con excepción acotada: [acceso-condicional-catalogo.md](acceso-condicional-catalogo.md) | Teams Rooms, CLI |
| Consentimiento, invitados o secretos sin límite | `Get-EntraConfiguracionTenant` | Ajuste del tenant, con flujo de solicitud antes de cerrar | Equipos de desarrollo |
| Rol permanente en Entra | `Get-EntraRolesPrivilegiados` | Convertir en elegible | Automatizaciones con ese usuario |
| Privilegios en AD y Entra a la vez | Cruce de inventarios | Cuenta solo en la nube | Bajo |
| Sin bloqueo de autenticación heredada | `Get-EntraAccesoCondicional` | Directiva, primero en solo informe | Impresoras, scripts SMTP |
| Aplicación con permisos altos o secretos vencidos | `Get-EntraAplicacionesRiesgo` | Reducir, federar, retirar | Integración detenida |

## Procedimiento

1. **Registrar** en `assets/registro-hallazgos.csv`: condición, evidencia, objeto, causa, propietario.
2. **Validar** con el propietario que no es una excepción aprobada.
3. **Agrupar por causa**: cien cuentas con la misma marca suelen ser un script de alta mal hecho. Corrige el script también.
4. **Proponer** corrección, alternativa temporal, impacto y reversión.
5. **Aprobar**: marca `Aprobado = SI` fila por fila.
6. **Ejecutar** en piloto y después en lotes pequeños.
7. **Verificar** repitiendo la misma detección.
8. **Prevenir**: directiva, alerta o ajuste de línea base para que no vuelva.

## Remediación asistida en AD

```powershell
.\Get-ADCuentasRiesgo.ps1 | Select-Object *, @{n='Aprobado';e={''}} |
  Export-Csv .\hallazgos.csv -NoTypeInformation -Encoding UTF8
# Revisar el CSV y escribir SI en las filas autorizadas
.\Invoke-ADRemediacion.ps1 -Hallazgos .\hallazgos.csv -Registro .\cambios.csv -WhatIf
.\Invoke-ADRemediacion.ps1 -Hallazgos .\hallazgos.csv -Registro .\cambios.csv
.\Invoke-ADRemediacion.ps1 -Revertir .\cambios.csv
```

Corrige marcas de cuenta, inactivas e Invitado. No toca Tier 0 salvo `-IncluirPrivilegiadas`, y deja como manual lo que necesita criterio: SPN, delegación, `sIDHistory`, contraseñas expuestas y grupos.

Quitar una marca **no** invalida una contraseña ya expuesta: el cambio de contraseña es un paso separado, con el propietario.

## Informe

Por hallazgo: qué es, por qué importa en una frase, evidencia con fecha, cuántos objetos, corrección, reversión, responsable y plazo. Resumen para dirección: tres riesgos principales, tendencia y decisiones que se necesitan. Indica siempre lo que no se pudo revisar.

## Fuentes

- https://learn.microsoft.com/defender-for-identity/security-assessment
- https://learn.microsoft.com/defender-for-identity/security-posture-assessments/accounts
- https://learn.microsoft.com/windows-server/identity/ad-ds/plan/security-best-practices/best-practices-for-securing-active-directory
