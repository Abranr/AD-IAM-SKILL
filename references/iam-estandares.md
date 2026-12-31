# Estándares técnicos de IAM

Funciones 2, 8, 10 y 11. Son valores **propuestos** para redactar el estándar: la política institucional y la regulación aplicable mandan. Al entregar uno, usa `assets/estandar-tecnico.md` y distingue qué viene de una norma, qué de Microsoft y qué es criterio propio.

Cada requisito lleva: identificador, texto con "debe", alcance, cómo se verifica, excepción permitida y propietario. Un requisito que no se puede comprobar no es un estándar.

## Autenticación (AUT)

| Id | Requisito | Verificación | Origen |
|----|-----------|--------------|--------|
| AUT-01 | Toda aplicación nueva debe autenticar con OIDC o SAML contra el proveedor corporativo | Evaluación de integración | Criterio, alineado con Learn |
| AUT-02 | Los administradores deben usar MFA resistente a suplantación | `Get-EntraMfaRegistro`, acceso condicional | Microsoft |
| AUT-03 | Todos los usuarios deben usar MFA | Acceso condicional | Microsoft |
| AUT-04 | La autenticación heredada debe estar bloqueada | `Get-EntraAccesoCondicional`, KQL | Microsoft |
| AUT-05 | Contraseña como factor único: 15 caracteres o más, 64 admitidos, lista de contraseñas prohibidas | PSO, protección de contraseñas de Entra (o [LPP](herramientas-comunidad.md)) | NIST SP 800-63B-4 |
| AUT-06 | Kerberos solo con AES; NTLM solo por excepción con fecha de fin | `Get-ADKerberosRC4`, eventos NTLM | Microsoft |
| AUT-07 | LDAP firmado o sobre TLS | Eventos 2887 y 2889 | Microsoft |
| AUT-08 | Las cuentas de servicio deben ser gMSA, dMSA o identidad administrada | `Get-ADCuentasRiesgo` | Microsoft |

La caducidad periódica de contraseñas no aporta por sí sola: exige el cambio ante indicio de compromiso. Si una regulación local pide rotación, prevalece y se documenta.

## Autorización (AZ)

| Id | Requisito | Verificación |
|----|-----------|--------------|
| AZ-01 | El acceso debe otorgarse por grupo o rol, nunca al usuario directamente | Asignaciones de aplicaciones, ACL |
| AZ-02 | Cada grupo que da acceso debe tener propietario y descripción | `managedBy`, propietarios en Entra |
| AZ-03 | El solicitante no debe aprobar su propio acceso | Directivas de aprobación |
| AZ-04 | Las funciones incompatibles deben estar definidas e impedidas | Matriz de separación de funciones |
| AZ-05 | Accesos privilegiados revisados cada trimestre; el resto, al menos cada año | Revisiones de acceso |
| AZ-06 | Los permisos de aplicación de Graph deben justificarse y revisarse | `Get-EntraAplicacionesRiesgo` |

## Sesiones (SES)

NIST SP 800-63B-4, nivel AAL2: reautenticación total recomendada en 24 horas como máximo e inactividad de 1 hora como máximo. Microsoft advierte que pedir credenciales con demasiada frecuencia hace a los usuarios más vulnerables: reserva los valores cortos para lo sensible.

| Id | Contexto | Reautenticación | Navegador persistente |
|----|----------|-----------------|-----------------------|
| SES-01 | Portales y roles administrativos | 4 horas o menos; PIM con reautenticación | Nunca |
| SES-02 | Equipo no administrado | 8 a 12 horas | Nunca |
| SES-03 | Equipo corporativo conforme | Valor predeterminado, con evaluación continua (CAE) | Permitido |
| SES-04 | Riesgo alto de usuario | Cada vez, con cambio de contraseña | Nunca |
| SES-05 | Aplicación propia | Cierre por inactividad y cierre de sesión que invalide en el servidor | Según datos |

- No combines "recordar MFA" con frecuencia de inicio de sesión, y no uses duración configurable de tokens para lo que cubre acceso condicional.
- **Brecha de sesión**: Entra ID no puede revocar la cookie que emite la propia aplicación. Hay que exigir duración corta, soporte de CAE o cierre de sesión coordinado en la evaluación de integración.
- Protección de tokens: consultar plataformas admitidas antes de exigirla.

## Privilegios (PRV)

| Id | Requisito | Verificación |
|----|-----------|--------------|
| PRV-01 | La cuenta administrativa debe ser distinta de la de uso diario | Convención de nombres, inventario |
| PRV-02 | Sin privilegio permanente en Entra, salvo emergencia | `Get-EntraRolesPrivilegiados` |
| PRV-03 | Menos de cinco Global Administrators y menos de cinco Domain Admins | Scripts de privilegios |
| PRV-04 | Tier 0 solo desde PAW de Tier 0 | GPO de restricción de inicio |
| PRV-05 | Administrador local único por equipo con Windows LAPS | `Get-LapsADPassword` |
| PRV-06 | Ninguna cuenta con privilegios a la vez en AD y Entra | Cruce de ambos inventarios |
| PRV-07 | Dos cuentas de emergencia, vigiladas y probadas cada 90 días | Registro de pruebas |

## De la política al control

Para la función 10, entrega una matriz:

| Política institucional | Requisito | Control técnico | Dónde se configura | Evidencia | Brecha |
|------------------------|-----------|-----------------|--------------------|-----------|--------|

Si la política dice algo que el control no puede cumplir, regístralo como brecha: no reinterpretes la política.

## Excepciones

Motivo, alcance exacto, riesgo, control compensatorio, propietario que la acepta y fecha de fin. Sin fecha no es una excepción, es otro estándar.

## Fuentes

- https://pages.nist.gov/800-63-4/sp800-63b.html
- https://learn.microsoft.com/entra/identity/conditional-access/concept-session-lifetime
- https://learn.microsoft.com/entra/identity/authentication/concepts-azure-multi-factor-authentication-prompts-session-lifetime
