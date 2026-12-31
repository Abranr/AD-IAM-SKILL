# Métodos de autenticación: retirada de SMS y paso a passkeys

Para planificar el fin del SMS y la voz, elegir tipo de passkey, dar la primera credencial y recuperar cuentas. Comprobado en Learn el 2026-12-22.

## Fechas

| Fecha | Qué ocurre |
|-------|------------|
| 2026-09-01 | Quien tenía SMS o voz queda habilitado para passkeys, de todo tipo, y la campaña de registro pasa a *Microsoft managed* |
| **2027-02-01** | Empieza la retirada del SMS y la voz que entrega Microsoft. Afecta a todos salvo los dos grupos siguientes |
| 2027-07-01 | Lo mismo para administradores globales y usuarios externos |

- Es el inicio de un despliegue: Microsoft no da fecha exacta por tenant. Prepárate para el primer día.
- Quien solo tenga SMS o voz deberá registrar una passkey **para poder entrar**, sin aplazarlo. No hay exclusión.
- Quien es *elegible* a administrador global en PIM y no lo ha activado cuenta como usuario normal: febrero. Los invitados internos, también.
- La exclusión temporal (`passkeyDynamicMigration`) solo frena la habilitación automática hasta febrero, no la retirada.
- Si una norma exige SMS, se contrata un proveedor de telefonía en Microsoft Security Store. No admite el SMS como **único** factor.

## Plan

1. **Medir**. Tres fuentes, porque ninguna basta sola:
   - `Get-EntraMfaRegistro.ps1 | Where-Object SoloTelefono`: personas sin otro método.
   - [entra-sms-voice-usage-analyzer](https://github.com/microsoft/entra-sms-voice-usage-analyzer) (Microsoft, MIT, solo lectura): alcance de la directiva. No lista usuarios ni uso.
   - Informe de actividad de métodos: quién lo usa de verdad.
2. Comprobar que `policyMigrationState` sea `migrationComplete`: si no, la configuración heredada de MFA y SSPR sigue contando.
3. Crear perfiles de passkey **antes** de que los usuarios registren por su cuenta.
4. Administradores primero, después las aplicaciones más usadas, después el resto.
5. Rediseñar altas, cambio de teléfono y mesa de ayuda. Ahí se bloquean las migraciones.
6. Exigirlo con intensidad de autenticación en acceso condicional: grupo voluntario, solo informe, ampliar. **Habilitar passkeys no protege mientras se siga aceptando algo más débil.**
7. Quitar SMS y voz de la directiva y vigilar los registros.

## Qué passkey para quién

| Persona | Tipo | Atestación |
|---------|------|------------|
| Administradores, Tier 0, directivos | Ligada al dispositivo: llave FIDO2 o Authenticator. Dos por persona | Exigida |
| Oficina con equipo administrado | Windows Hello para empresas o Platform SSO en Mac | Según política |
| Resto | Sincronizada (iCloud, Google) o en Authenticator | No es posible en las sincronizadas |
| Planta, quiosco, sin móvil | Llave FIDO2 o certificado | Exigida si el modelo está homologado |
| Escritorio virtual | Certificado o SSO de Azure Virtual Desktop | No aplica |
| Invitados | La de su propio tenant, con confianza de MFA entre tenants | Fuera de tu control |

- La empresa no puede ver ni limitar en qué dispositivos está una passkey sincronizada. Si eso es un requisito, usa ligadas al dispositivo.
- La atestación solo se comprueba **al registrar**: activarla después no invalida las anteriores.
- Un usuario en varios perfiles puede registrar si cumple **uno** de ellos: un perfil amplio para todos anula el estricto de los administradores. Exclúyelos del amplio y exige la intensidad adecuada en acceso condicional.
- Una lista antigua de AAGUID bloqueará las sincronizadas: revísala.
- Activar los perfiles de passkey no tiene vuelta atrás.

## Primera credencial y recuperación

| Situación | Procedimiento |
|-----------|---------------|
| Alta | Pase de acceso temporal (TAP) de un solo uso, entregado tras verificar identidad; registrar passkey en el momento |
| Teléfono nuevo | Segunda passkey o TAP. Comprueba que el flujo no caiga de nuevo en SMS |
| Llave perdida | Eliminar el método, revocar sesiones, TAP, llave nueva |
| Cuenta de emergencia | Dos llaves FIDO2 en lugares distintos, probadas cada trimestre |

La mesa de ayuda es la vía de ataque preferida: verificación por canal independiente, nunca por datos personales, y aprobación de otra persona para administradores. Avisa de cada TAP emitido.

## Limitar el robo de sesión

Una passkey impide robar la credencial, no el token ya emitido. La **red compatible** de Global Secure Access (P1) bloquea el uso de un token de refresco fuera de los equipos con el cliente. Cómo configurarla: [acceso-condicional-catalogo.md](acceso-condicional-catalogo.md).

## Fuentes

- https://learn.microsoft.com/entra/identity/authentication/concept-sms-voice-retirement
- https://learn.microsoft.com/entra/identity/authentication/concept-sms-voice-retirement-faq
- https://learn.microsoft.com/entra/identity/authentication/how-to-authentication-passkeys-fido2
- https://learn.microsoft.com/entra/identity/authentication/howto-authentication-temporary-access-pass
- Lecciones de despliegue: notas de los episodios de Entra.Chat con General Motors, FIDO Alliance y Microsoft (agosto a noviembre de 2026), en https://entra.news/podcast
