# Detección y respuesta a incidentes de identidad

Orientada a defender: reconocer, contener, recuperar. Si hay indicios de compromiso del dominio o de un administrador global, activa el proceso de respuesta a incidentes de la organización y valora ayuda especializada **antes** de tocar nada.

## Primera hora

1. **No avises al intruso**: comunícate por un canal que no dependa del entorno afectado (ni su correo ni su Teams).
2. **Conserva evidencia** antes de limpiar: registros de seguridad de todos los DC, exportación de registros de Entra, copia de estado de objetos afectados. Amplía el tamaño de los registros si rotan en horas.
3. **Trabaja desde un equipo limpio** con cuentas nuevas: usar un administrador en un equipo comprometido entrega sus credenciales.
4. **Delimita**: qué cuentas, qué equipos, desde cuándo, y si llega a Tier 0.
5. **Expulsa de una vez**: contener una cuenta y dejar otras tres vías abiertas solo informa al atacante. Excepción: si hay daño en curso (cifrado, fuga), contén ya.

## Indicios en AD

| Indicio | Dónde mirar | Falsos positivos |
|---------|-------------|------------------|
| Replicación desde un origen que no es DC (DCSync) | 4662 con los GUID de replicación, cruzado con la IP del 4624 | Cuenta de Entra Connect con PHS, herramientas de copia |
| Ticket dorado | 4769 sin 4768 previo en ningún DC, cuenta inexistente, vigencia superior a la política | DC sin enviar registros |
| Solicitudes masivas de tickets de servicio | 4769: muchos SPN distintos por una cuenta en minutos, cifrado 0x17 | Escáneres, monitorización |
| Difusión de contraseñas | 4771 (0x18), 4776 y 4625: muchas cuentas, un origen | Aplicación con contraseña caducada |
| Persistencia en permisos | 5136 en AdminSDHolder, raíz del dominio, OU de DC, plantillas | Instalación de Exchange u otros productos |
| sIDHistory | 4765, 4766 | Migración autorizada |
| Certificado fraudulento | 4886 y 4887 con solicitante distinto del sujeto | Agentes de inscripción legítimos |
| UPN cambiado al nombre de otra cuenta | 5136 o 4738 en `userPrincipalName`, seguido de 4724 o 4723 en la cuenta objetivo | Cambio de nombre real |
| GPO modificada | 5136 en `groupPolicyContainer`, cambio de fecha en SYSVOL | Cambio autorizado |
| Registros borrados | 1102 | Ninguno sin ticket |

No basta un evento aislado: junta cuenta, origen, hora y cambio posterior. Con Defender for Identity, varias de estas detecciones ya existen; algunas tienen periodo de aprendizaje.

### Kerberos en 2026: KerberLoss y ResetNightmare

| CVE | Corregida | Qué permitía | Qué revisar |
|-----|-----------|--------------|-------------|
| CVE-2026-25177 | Marzo de 2026 | SPN con caracteres Unicode invisibles que chocan con el legítimo | SPN no ASCII |
| CVE-2026-27912 | Abril de 2026 | Restablecer la contraseña de otra cuenta poniendo su `sAMAccountName` como UPN propio | UPN sin sufijo igual a otra cuenta; quién puede escribir `userPrincipalName` |

Parchear **todos** los DC no elimina lo que el atacante ya dejó. `Get-ADObjetosAnomalos.ps1` busca ambos rastros. Fechas según la publicación de Semperis y NVD: confirma el KB de tu versión en MSRC.

## Sin registros de seguridad: metadatos de replicación

Cada DC guarda cuándo cambió cada atributo y en qué DC se originó, aunque los registros hayan rotado o los hayan borrado. Idea tomada de ADTimeline (ANSSI).

```powershell
.\Get-ADCronologiaCambios.ps1 -Dias 60 | Sort-Object Fecha -Descending | Format-Table -AutoSize
.\Get-ADPersistencia.ps1 | Where-Object Severidad -in 'Alta', 'Critica'
```

- **No dice quién**: cruza la hora y el DC de origen con los eventos 4624, 5136 o 4728 que queden.
- Solo conserva el **último** cambio de cada atributo. `Version` mucho mayor que en objetos parecidos indica muchos cambios.
- Los miembros retirados de un grupo se ven durante la vigencia de desecho, normalmente 180 días. Delata a quien entró y salió.
- Ejecútalo **antes** de corregir: cada corrección sobrescribe la evidencia.
- Un intruso con control de un DC pudo falsearlos: que no haya rastro no demuestra que no pasó nada.

Accesos que sobreviven a un cambio de contraseña: credencial de clave, mapeo de certificado, certificado ya emitido, sIDHistory, permisos en AdminSDHolder y clave raíz KDS conocida (permite calcular las contraseñas de gMSA).

## Señuelos

Una cuenta que nadie usa y cuya actividad siempre es sospechosa. Bajo coste y muy pocos falsos positivos.

- **Con Defender for Identity**: etiqueta usuarios o dispositivos como *Honeytoken* (Configuración, Identidades). Alerta por autenticación, consultas LDAP, cambio de atributos y cambio de grupos.
- **Sin él**: cuenta con nombre creíble, un SPN de un servicio que no existe, contraseña aleatoria larga y sin permisos reales. Alerta ante 4768, 4769, 4625 o 4662 sobre ella.
- Excluye del aviso los escáneres e inventarios conocidos, por cuenta y equipo.
- **GPO señuelo**: una GPO sin vincular o vinculada a una OU señuelo, con una `Groups.xml` que lleva una `cpassword` de relleno (el mismo truco que [proteccion-credenciales](proteccion-credenciales.md) dice eliminar de las GPO reales). Audita su SYSVOL (SACL de lectura) y alerta ante cualquier acceso: 4663 o 5145 sobre ese archivo, nunca legítimo.
- **Ruta falsa en el grafo**: un permiso real (`GenericAll`, `WriteDACL`, pertenencia a un grupo) que un cuentahabiente normal no debería tener, apuntando a la cuenta o grupo señuelo, para que BloodHound la muestre como camino de ataque. El uso de ese permiso (5136 sobre el objeto señuelo) es el disparador, no su sola existencia.
- Todo señuelo necesita quedar fuera de los informes de limpieza e inventario que sí recorren cuentas inactivas o grupos vacíos, o un día se borra solo.
- No le des privilegios reales ni una contraseña débil: sería una puerta, no una trampa. No publiques credenciales válidas en SYSVOL.
- Documéntala solo para quien responde a la alerta, e inclúyela en la certificación de cuentas para que nadie la "limpie".

## Contener y recuperar AD

| Alcance | Acción |
|---------|--------|
| Una cuenta | `Invoke-IAMBaja.ps1` o sus pasos; revisar qué tocó |
| Cuenta de servicio | Cambiar contraseña con el dueño presente; mejor sustituir por gMSA |
| Equipo | Aislar, no apagar si hace falta memoria; rotar LAPS y todo lo que inició sesión allí |
| CA | Revocar, publicar CRL, corregir la plantilla; si se expuso la clave, reconstruir la PKI |
| Tier 0 | Plan de expulsión coordinado o recuperación del bosque: [backup-recuperacion.md](backup-recuperacion.md) |

Lista de persistencias que hay que descartar antes de dar por cerrado: miembros y ACL de grupos privilegiados, AdminSDHolder, DCSync, delegaciones sobre OU, RBCD hacia DC, sIDHistory, GPO y scripts, tareas y servicios en DC, plantillas y certificados emitidos, `dSHeuristics`, claves KDS y gMSA, confianzas, contraseña DSRM, dMSA y agentes con control de DC.

### krbtgt: dos situaciones, dos ritmos

| Situación | Ritmo | Efecto |
|-----------|-------|--------|
| Rotación periódica | Dos restablecimientos separados por más que la vigencia máxima del ticket (10 horas por defecto) y con la replicación terminada | Casi imperceptible |
| Intrusión activa | La guía del equipo de respuesta de Microsoft indica dos restablecimientos **seguidos** | Invalida los tickets: reinicios, servicios caídos. Decisión de negocio |

En ambos casos: todos los DC que se conservan deben estar accesibles, y se comprueba la replicación entre uno y otro. Un restablecimiento no expulsa a nadie si la vía de entrada sigue abierta. Cada RODC tiene su propia cuenta. Existe un script de la comunidad con modo de simulación: [herramientas-comunidad.md](herramientas-comunidad.md).

## Entra ID

### Usuario comprometido

1. Conservar registros de inicio de sesión y de auditoría.
2. Si es híbrido: deshabilitar en AD y cambiar la contraseña dos veces.
3. Deshabilitar en Entra, revocar sesiones y deshabilitar dispositivos registrados.
4. Revisar **métodos de autenticación** agregados, dispositivos nuevos, reglas de buzón y reenvíos, consentimientos a aplicaciones y roles activados.
5. Confirmar el compromiso en ID Protection y exigir registro de MFA nuevo.
6. Al devolver el acceso: contraseña nueva, método resistente a suplantación y vigilancia reforzada.

El token de acceso emitido sigue siendo válido hasta caducar, salvo en aplicaciones con evaluación continua de acceso.

### Aplicación comprometida o maliciosa

1. Identificar si es propia o de un tercero, y su propietario.
2. Revisar inicios de sesión de la entidad de servicio: ubicación, hora, recurso.
3. Revisar en auditoría credenciales agregadas, consentimientos, permisos y URI de redirección.
4. **Deshabilitar** la entidad de servicio (`accountEnabled = false`), no borrarla: se conserva la evidencia y se puede revertir.
5. Agregar una credencial nueva y retirar las antiguas en la aplicación **y** en la entidad de servicio.
6. Rotar los secretos de Key Vault que podía leer.
7. Vigilar que no vuelva a habilitarse.

### AD comprometido: evitar que caiga el tenant

Si se pierde el control de AD, da por conocidas las contraseñas y los secretos guardados en servidores locales. Son decisiones con impacto en toda la empresa: **quién las autoriza debe estar escrito antes del incidente**.

Primero, cortar los caminos hacia Entra:

1. Entrar con una cuenta de emergencia solo en la nube, desde un equipo que no dependa de AD.
2. Detener la sincronización: deshabilitar la identidad de Connect Sync (aplicación o cuenta `Sync_*`) y los agentes de Cloud Sync.
3. Quitar los roles de las cuentas **sincronizadas** desde AD.
4. Acceso condicional para administradores: método resistente a suplantación y dispositivo de confianza, sin excepciones por ubicación.
5. Aplicaciones con permisos altos cuyos secretos vivan en servidores locales: deshabilitar o rotar, empezando por `Get-EntraAplicacionesRiesgo.ps1`.

Después, las cuentas de usuario:

6. Deshabilitar Seamless SSO: con la clave de `AZUREADSSOACC$` se suplanta a cualquier usuario sincronizado sin conocer su contraseña.
7. MFA para todos y registro de métodos restringido, para que el atacante no registre el suyo.
8. Retirar las redes de la empresa de las ubicaciones de confianza.
9. Si la autenticación depende de AD (PTA o federación), pasar a la nube solo con hashes ya sincronizados y un plan. Con PHS previo es mucho más sencillo.
10. Escritura diferida de contraseñas: suspenderla evita llevar las contraseñas nuevas al AD comprometido, pero deja sin autoservicio a los usuarios.

Qué preparar antes: administradores solo en la nube, PHS activo, Seamless SSO retirado si no hace falta, lista de aplicaciones con secretos locales y un ensayo anual. Orden adaptado del playbook de la comunidad citado abajo; contrástalo con tu equipo de respuesta.

### Tenant

Revisa federación de dominios, directivas de acceso condicional y sus exclusiones, acceso entre tenants, administradores globales, acceso elevado en Azure, relaciones de socios y cuentas de sincronización. Las directivas de acceso condicional y las ubicaciones eliminadas se pueden restaurar durante 30 días: hazlo primero en solo informe. Las modificadas no van a la papelera: hace falta la línea base exportada o Microsoft Entra Backup and Recovery.

## Códigos de inicio de sesión

`ResultType` es texto. Los códigos pueden cambiar: consulta `https://login.microsoftonline.com/error?code=<código>`.

| Código | Significado | Interés |
|--------|-------------|---------|
| 50126 | Usuario o contraseña incorrectos | En volumen: difusión o relleno de credenciales |
| 50053 | Cuenta bloqueada, o IP maliciosa | Ataque en curso |
| 50034 | El usuario no existe | Enumeración |
| 50055 | Contraseña caducada | La contraseña era **correcta** |
| 50057 | Cuenta deshabilitada | Uso de una cuenta dada de baja |
| 50074, 50076 | Falta superar MFA | La contraseña puede estar expuesta |
| 500121 | No completó la petición de MFA | Repetido: fatiga de MFA |
| 50072, 50079 | Debe registrar MFA | Cuenta que un atacante podría registrar |
| 53003 | Bloqueado por acceso condicional | El control funciona; mirar quién y por qué |
| 53000, 53001 | Dispositivo no conforme o no unido | Equipo ajeno |
| 50105 | Sin asignación a la aplicación | Sondeo o falta de permiso |
| 7000215, 7000222 | Secreto de aplicación no válido o caducado | Fallo de integración o prueba de secretos |

## Consultas KQL

```kusto
// Difusión de contraseñas: muchas cuentas desde una IP, y si alguna entró
SigninLogs
| where TimeGenerated > ago(1d)
| summarize Cuentas = dcountif(UserPrincipalName, ResultType == "50126"),
            Entraron = make_set_if(UserPrincipalName, ResultType == "0", 20) by IPAddress, bin(TimeGenerated, 1h)
| where Cuentas >= 10

// Fatiga de MFA: varias negativas y después un acceso
SigninLogs
| where TimeGenerated > ago(1d) and ResultType in ("500121", "0")
| summarize Negativas = countif(ResultType == "500121"),
            UltimaNegativa = maxif(TimeGenerated, ResultType == "500121"),
            UltimoAcceso = maxif(TimeGenerated, ResultType == "0") by UserPrincipalName
| where Negativas >= 5 and UltimoAcceso between (UltimaNegativa .. UltimaNegativa + 30m)

// Credenciales agregadas a aplicaciones
AuditLogs
| where TimeGenerated > ago(30d)
| where OperationName has "service principal credentials" or OperationName has "Certificates and secrets management"
| project TimeGenerated, OperationName, Actor = coalesce(tostring(InitiatedBy.user.userPrincipalName), tostring(InitiatedBy.app.displayName)),
          Aplicacion = tostring(TargetResources[0].displayName)

// Cambios de federación o autenticación de dominios: siempre se investigan
AuditLogs
| where OperationName in ("Set federation settings on domain", "Set domain authentication")

// Código de dispositivo
SigninLogs
| where TimeGenerated > ago(30d) and AuthenticationProtocol == "deviceCode"
| summarize Usos = count(), IPs = dcount(IPAddress) by UserPrincipalName, AppDisplayName
```

Ajusta umbrales con dos semanas de datos propios antes de convertirlas en alerta.

## Después

Cronología con evidencia, causa raíz, qué control falló o faltó, y tareas con dueño y fecha en `assets/registro-hallazgos.csv`. Ensaya la expulsión y la recuperación al menos una vez al año.

## Fuentes

- https://learn.microsoft.com/security/ransomware/incident-response-playbook-dart-ransomware-approach
- https://learn.microsoft.com/security/operations/incident-response-playbook-compromised-malicious-app
- https://learn.microsoft.com/entra/identity/users/users-revoke-access
- https://learn.microsoft.com/windows-server/identity/ad-ds/manage/forest-recovery-guide/ad-forest-recovery-reset-the-krbtgt-password
- https://learn.microsoft.com/defender-for-identity/entity-tags
- https://learn.microsoft.com/entra/identity-platform/reference-error-codes
- https://learn.microsoft.com/entra/architecture/recover-from-deletions
- https://github.com/Cloud-Architekt/AzureAD-Attack-Defense (capítulo sobre movimiento de AD a Entra)
- https://nvd.nist.gov/vuln/detail/CVE-2026-27912
- GPO señuelo y rutas falsas en el grafo: adaptado de la skill `deploying-active-directory-honeytokens` (mukul975/Anthropic-Cybersecurity-Skills, Apache-2.0), solo en su parte de detección
