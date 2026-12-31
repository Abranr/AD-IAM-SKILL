# Kerberos y cuentas de servicio

## Tipos de cifrado (`msDS-SupportedEncryptionTypes`)

| Valor | Significado |
|-------|-------------|
| Vacío o 0 | Se usa `DefaultDomainSupportedEncTypes` del KDC |
| 0x4 | Solo RC4 |
| 0x18 (24) | AES128 y AES256: objetivo |
| 0x1C (28) | RC4 y AES |
| 0x24 (36) | Ticket RC4 con clave de sesión AES: excepción documentada en KB5073381 |

En los eventos, el tipo del ticket es otro código: `0x11` AES128, `0x12` AES256, `0x17` RC4.

## RC4 después de julio de 2026

- Abril de 2026: el valor predeterminado del KDC pasó a `0x18` para cuentas sin configuración explícita, con reversión manual. Julio de 2026: se eliminó `RC4DefaultDisablementPhase` y el modo auditoría.
- RC4 solo funciona ya si se configura de forma explícita. Un `DefaultDomainSupportedEncTypes` definido a mano se sigue respetando: si incluye RC4, el DC registra el evento 205 y todo el dominio queda expuesto.

| Evento KDCSVC (registro System) | Causa | Corrección |
|--------------------------------|-------|------------|
| 201 / 203 | El cliente solo ofrece RC4 | Actualizar o reconfigurar el cliente |
| 202 / 204 | El servicio no tiene claves AES | Cambiar la contraseña de la cuenta (dos veces si es muy antigua) |
| 205 | El DC permite RC4 de forma explícita | Retirar RC4 de `DefaultDomainSupportedEncTypes` |
| 206 / 208 | Servicio solo AES y cliente sin AES | Actualizar el cliente |
| 207 / 209 | Servicio solo AES pero sin claves AES | Cambiar la contraseña |

El primer número es advertencia (auditoría) y el segundo bloqueo. Error típico: `KDC_ERR_ETYPE_NOTSUPP` (0xE en 4769). Prueba desde el cliente: `klist purge` y `klist get HTTP/app.contoso.com`. Microsoft publica dos scripts de lectura para inventariar claves y uso, `List-AccountKeys.ps1` y `Get-KerbEncryptionUsage.ps1`, en https://github.com/microsoft/Kerberos-Crypto

Equipos no Windows: si el keytab solo tiene RC4, regenera el keytab con AES. La ausencia de eventos en el DC no garantiza que el servicio acepte AES, porque el fallo puede verse solo en el servicio. Último recurso: `0x24` en **esa** cuenta, con fecha de retirada.

## Otros cambios de Windows Server 2025

| Área | Comportamiento | Qué probar |
|------|----------------|------------|
| TGT | El KDC no emite TGT con RC4 | Cuentas y clientes sin AES, antes de introducir el primer DC 2025 |
| Registro | Ya no se respeta `SupportedEncryptionTypes` en `Lsa\Kerberos\Parameters` | Pasar a la GPO "Configurar tipos de cifrado permitidos para Kerberos" |
| Cambio de contraseña | Bloqueados los métodos SAM RPC antiguos; se acepta el que usa AES | Portales de contraseñas, mesa de ayuda, dispositivos |
| Protected Users | Bloqueado todo cambio remoto de contraseña por SAM RPC | Procedimiento de cambio para administradores |
| PKINIT | Admite más algoritmos | Tarjeta inteligente y certificados de los DC |
| SMB | El cliente puede bloquear NTLM saliente | `net use \\srv\recurso /blockntlm` como prueba puntual |

Permitir AES por GPO no crea claves AES: hay que cambiar la contraseña de la cuenta. En confianzas entre bosques, comprueba también el cifrado del objeto de confianza.

## Migrar de NTLM a Kerberos

No empieces bloqueando. Secuencia:

1. **Auditar** un ciclo de negocio completo, incluidas tareas mensuales y recuperación: `Microsoft-Windows-NTLM/Operational`, 4776 (origen, sin destino) y 4624 en el servidor (paquete de autenticación).
2. **Clasificar** cada flujo: cliente, cuenta, servicio, nombre usado, causa y responsable.
3. **Corregir** por servicio:

| Causa | Corrección |
|-------|------------|
| Acceso por IP o alias sin SPN | Usar nombre DNS con SPN válido |
| SPN ausente, duplicado o en otra cuenta | `setspn -Q`, `setspn -X`, `setspn -S` |
| La aplicación pide NTLM de forma explícita | Configurar Negotiate o actualizarla |
| Cuenta local o grupo de trabajo | Rediseñar el acceso o excepción acotada |
| Doble salto | Delegación restringida o basada en recursos, nunca sin restricciones |

4. **Demostrar**: `klist purge`, `klist get <SPN>`, 4769 en el DC y 4624 con paquete Kerberos en el destino. Que la aplicación responda no basta: pudo usar NTLM.
5. **Restringir** en un piloto y ampliar. Cada excepción con propietario, controles compensatorios y fecha de fin.

## krbtgt

- Cada rotación son dos restablecimientos separados por más que la vida máxima del ticket (10 horas por defecto) y con la replicación confirmada entre ambos. Hacerlos seguidos invalida los TGT vigentes: solo ante una intrusión, ver [respuesta-incidentes.md](respuesta-incidentes.md).
- Defender for Identity avisa a los 180 días. Microsoft no fija un intervalo obligatorio.
- Cada RODC tiene su propia `krbtgt_<número>`: no las borres.

```powershell
Get-ADUser -LDAPFilter '(sAMAccountName=krbtgt*)' -Properties PasswordLastSet, msDS-KeyVersionNumber | Select-Object SamAccountName, PasswordLastSet, msDS-KeyVersionNumber
```

## SPN

```powershell
setspn -X -F                    # duplicados en el bosque
setspn -L CONTOSO\svc_sql
setspn -S HTTP/app.contoso.com CONTOSO\svc_app   # -S comprueba duplicados antes de agregar (cambio)
```

`KRB_AP_ERR_MODIFIED` suele significar SPN en la cuenta equivocada o contraseña no replicada.

## Delegación

| Tipo | Dónde se ve | Postura |
|------|-------------|---------|
| Sin restricciones | `TrustedForDelegation` | Solo en DC. Eliminar del resto |
| Restringida | `msDS-AllowedToDelegateTo` | Aceptable si el destino no es Tier 0 |
| Con transición de protocolo | `TrustedToAuthForDelegation` | Revisar con cuidado |
| Basada en recursos (RBCD) | `msDS-AllowedToActOnBehalfOfOtherIdentity` | Preferible, vigilando quién puede escribir el atributo |

## Elegir cuenta de servicio

| Opción | Cuándo |
|--------|--------|
| Cuenta virtual o de equipo | Servicio en un solo servidor sin identidad propia |
| gMSA | Opción general: uno o varios servidores, rotación automática cada 30 días |
| dMSA | Todo en Server 2025 y migración de una cuenta existente |
| Usuario tradicional | Solo si la aplicación no admite lo anterior: 25 caracteres o más, AES, privilegio mínimo, sin inicio interactivo, propietario |

### gMSA

```powershell
Get-KdsRootKey                              # si no hay ninguna:
Add-KdsRootKey -EffectiveImmediately        # utilizable tras 10 horas (cambio)
New-ADServiceAccount -Name gmsa-app01 -DNSHostName gmsa-app01.contoso.com -PrincipalsAllowedToRetrieveManagedPassword GG-Hosts-App01 -KerberosEncryptionType AES128, AES256
# En cada servidor autorizado:
Install-ADServiceAccount gmsa-app01 ; Test-ADServiceAccount gmsa-app01
```

- Configura el servicio como `CONTOSO\gmsa-app01$` con contraseña vacía.
- El servidor debe reiniciar (o purgar los tickets de SYSTEM: `klist -li 0x3e7 purge`) para ver su nuevo grupo.
- Nombre de 15 caracteres como máximo y único en el bosque. El intervalo de rotación solo se define al crear.
- Quien puede leer la contraseña o la clave raíz KDS controla el servicio: ambas son del nivel de la cuenta.

Migración: inventariar SPN y uso, crear gMSA, probar en un servidor, mover SPN y permisos, cambiar el servicio, vigilar, **deshabilitar** la cuenta vieja unas semanas y luego borrar.

### dMSA (Server 2025)

- Exige al menos un DC con Server 2025 localizable y todos los equipos que usan la cuenta compatibles.
- Flujo: `New-ADServiceAccount -CreateDelegatedServiceAccount`, `Start-ADServiceAccountMigration`, esperar (Microsoft recomienda unos 28 días y nunca menos de 14), `Complete-ADServiceAccountMigration`. Todos llevan `-Identity <dMSA> -SupersededAccount <DN>`. Reversión: `Undo-ADServiceAccountMigration` retrocede una fase; `Reset-ADServiceAccountMigration` desvincula las cuentas. No borres la cuenta original.
- No se puede migrar de gMSA a dMSA. La delegación sin restricciones deja de funcionar.
- Los clientes necesitan `DelegatedMSAEnabled = 1` o la GPO equivalente de Kerberos.
- El ejemplo de Learn que usa `Set-ADServiceAccount -Properties` para `msDS-DelegatedMSAState` no es sintaxis válida del cmdlet; usa `-Replace @{'msDS-DelegatedMSAState' = 3}`.
- CVE-2025-53779 ("BadSuccessor"): elevación de privilegios mediante dMSA, corregida en agosto de 2025. Mantén parcheados los DC con Server 2025 y revisa quién puede crear objetos secundarios en las OU. Detalle en MSRC.

## Inventariar cuentas de usuario con SPN

`Get-ADSpnUsuarios.ps1` relaciona cada cuenta con sus servidores y señala las que no atienden a ninguno localizable. Orden de trabajo:

1. Privilegiadas con SPN: quitar el SPN o el privilegio.
2. Sin servidor localizable: buscar 4769 en todos los DC durante 30 días. Sin uso, retirar el SPN, esperar y deshabilitar. Guarda el valor anterior para revertir.
3. Contraseña antigua: rotar con 25 caracteres o más, o pasar a gMSA o dMSA.

## Fuentes

- https://learn.microsoft.com/training/modules/active-directory-authentication-kerberos/
- https://learn.microsoft.com/windows-server/security/kerberos/detect-remediate-rc4-kerberos
- https://support.microsoft.com/help/5073381
- https://learn.microsoft.com/windows-server/identity/ad-ds/manage/delegated-managed-service-accounts/delegated-managed-service-accounts-overview
- https://learn.microsoft.com/windows-server/identity/ad-ds/manage/group-managed-service-accounts/group-managed-service-accounts/manage-group-managed-service-accounts
