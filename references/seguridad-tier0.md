# Seguridad de AD: Tier 0, privilegios y protocolos

Robo y retransmisión de credenciales en los equipos: [proteccion-credenciales](proteccion-credenciales.md). Qué ataque cierra cada control: [ataques-deteccion](ataques-deteccion.md).

## Modelo de niveles

| Tier | Contiene | Se administra desde |
|------|----------|---------------------|
| 0 | DC, AD CS, AD FS, Entra Connect y Cloud Sync, cuentas y grupos de Tier 0, y los sistemas que los respaldan, supervisan, parchean o virtualizan | PAW Tier 0 |
| 1 | Servidores miembro y aplicaciones | PAW Tier 1 |
| 2 | Equipos y soporte de usuario | PAW Tier 2 |

- Una cuenta, grupo o cuenta de servicio pertenece a un solo nivel. El teclado donde se escribe la credencial define el nivel de la sesión; un servidor de salto hereda el nivel de lo que pasa por él.
- Aplícalo con GPO en los niveles inferiores: denegar a las cuentas de Tier 0 el inicio de sesión local, por RDP, desde la red, como servicio y como lote. Prueba antes y excluye cuentas de emergencia.
- Exchange suele figurar en Tier 1, pero sus permisos en AD por defecto pueden justificar tratarlo como Tier 0.
- Antipatrones: agentes de copia, monitorización o EDR con Domain Admins; trabajo diario con Domain Admins; cuentas de servicio compartidas entre niveles.

## Grupos privilegiados por SID

| Grupo | SID | Objetivo |
|-------|-----|----------|
| Administrators | S-1-5-32-544 | Solo Tier 0 |
| Domain Admins | dominio-512 | Menos de 5 personas, sin cuentas de servicio |
| Enterprise Admins | raíz-519 | Vacío |
| Schema Admins | raíz-518 | Vacío |
| Group Policy Creator Owners | dominio-520 | Vacío |
| Account Operators | S-1-5-32-548 | Vacío |
| Server Operators | S-1-5-32-549 | Vacío |
| Print Operators | S-1-5-32-550 | Vacío |
| Backup Operators | S-1-5-32-551 | Vacío o mínimo |
| Key Admins, Enterprise Key Admins | dominio-526, raíz-527 | Vacío salvo uso justificado |
| Cert Publishers | dominio-517 | Solo servidores CA |
| DnsAdmins | Sin RID fijo | Tratar como Tier 0 |
| Protected Users | dominio-525 | Administradores (personas) |

Otros RID: 500 Administrador integrado, 501 Invitado, 502 krbtgt, 516 DC, 521 RODC.

Equivalentes a Domain Admins aunque no estén en el grupo: DCSync, control sobre AdminSDHolder o la raíz del dominio, edición de GPO de los DC, restablecer contraseñas de administradores, administrar la CA, el hipervisor o las copias de los DC.

## AdminSDHolder y SDProp

Cada 60 minutos, en el emulador de PDC, SDProp copia el ACL de `CN=AdminSDHolder,CN=System` a los objetos protegidos y desactiva su herencia. Al sacar a alguien de un grupo protegido, `adminCount` sigue en 1 y la herencia sigue desactivada: hay que corregir ambos a mano. Un permiso extraño en AdminSDHolder es persistencia, no un detalle.

## Protected Users

Efectos no configurables: sin NTLM, sin DES ni RC4, sin delegación, TGT de 4 horas sin renovación, sin inicio de sesión sin conexión. Requiere nivel de dominio 2012 R2.

1. Confirma que la cuenta tiene claves AES (contraseña cambiada con nivel 2008 o superior).
2. Prueba con una cuenta; revisa los registros `ProtectedUserFailures-DomainController` (100 NTLM, 104 DES/RC4). Vienen desactivados.
3. Amplía por grupos pequeños y conserva una cuenta de emergencia fuera y vigilada.
4. **Nunca** agregues cuentas de servicio ni de equipo.

Complemento: `AccountNotDelegated` en las cuentas privilegiadas, y Authentication Policies y Silos para limitar desde qué equipos obtienen TGT. El Administrador integrado (RID 500) está exento de las directivas de autenticación.

**Usa los dos controles a la vez.** Los derechos de inicio de sesión por GPO los aplica el propio servidor, y un administrador local puede anularlos. Las directivas de autenticación las aplica el DC al emitir el ticket, pero no cubren NTLM ni al RID 500. Protected Users cierra el hueco de NTLM.

**Cuidado con el modo inicial**: en el Centro de administración de AD la directiva nueva se crea **aplicada**, salvo que marques que solo audite. Con `New-ADAuthenticationPolicy` es al revés: audita, salvo que uses `-Enforce`. Empieza siempre en auditoría o puedes dejar fuera a los administradores. Exige nivel de dominio 2012 R2 y, para condiciones por equipo, claims y protección de Kerberos (armoring) en DC y clientes.

| Registro `AuthenticationPolicyFailures-DomainController` | En auditoría | Aplicada |
|---|---|---|
| TGT desde un equipo no permitido | 305 | 105 |
| Ticket de servicio no permitido | 306 | 106 |
| NTLM rechazado por la directiva | | 101 |

## Windows LAPS

1. `Update-LapsADSchema` (una vez por bosque, cambia el esquema).
2. `Set-LapsADComputerSelfPermission -Identity <OU>`
3. `Set-LapsADReadPasswordPermission` y `Set-LapsADResetPasswordPermission` a grupos concretos.
4. `Find-LapsADExtendedRights -Identity <OU>`: solo deberían aparecer SYSTEM y Domain Admins.
5. GPO: `BackupDirectory = 2` (AD) o `1` (Entra ID), cifrado activado, `ADPasswordEncryptionPrincipal` según el nivel, y respaldo de DSRM en los DC.
6. Verifica el evento 10018 y `Get-LapsADPassword -Identity PC01` (sin `-AsPlainText` no revela el valor).

El cifrado y DSRM requieren nivel de dominio 2016; DSRM además DC con Server 2019 o posterior. No mezcles LAPS heredado y Windows LAPS sobre la misma cuenta.

## LDAP

| Capa | Protege | Aplica a |
|------|---------|----------|
| Firma | Integridad | SASL sin TLS (389) |
| Sellado | Integridad y confidencialidad | SASL sin TLS (389) |
| TLS | Todo el canal | 636 o StartTLS |
| Channel binding | Retransmisión de NTLM | SASL sobre TLS |

1. Eventos 2886 y 2887 (Directory Service): hay enlaces sin firmar.
2. Sube `16 LDAP Interface Events` a 2 de forma temporal: el 2889 da IP y cuenta de cada cliente.
3. Corrige los clientes; los enlaces simples solo sobre TLS.
4. Exige firma por GPO, OU de DC por etapas. El 2888 cuenta los rechazos.
5. Channel binding: `When supported` (1), revisar 3039, 3074 y 3075 (con el mismo diagnóstico en 2), y después `Always` (2). Con `Never`, el DC solo avisa con 3040 y 3041. Los eventos 3074 y 3075 necesitan Server 2019 (octubre de 2023) o 2022 (agosto de 2023) en adelante.

Server 2025 en implementaciones nuevas exige firma y usa channel binding `When supported`; en Server 2022 y anteriores nada de eso se exige por defecto.

## NTLM

- NTLMv1 se eliminó en Windows 11 24H2 y Server 2025. Localiza su uso en DC anteriores con el evento 4624 (`Package Name (NTLM only): NTLM V1`), ignorando ANONYMOUS LOGON.
- Audita antes de restringir: directivas `Network security: Restrict NTLM: Audit...` y registro `Microsoft-Windows-NTLM/Operational`.
- Causas típicas de NTLM: acceso por IP, SPN ausente o duplicado, aplicaciones que lo fuerzan, cuentas locales.

## Otros controles de alto valor

- Print Spooler deshabilitado en los DC; sin navegación ni otros roles.
- Credential Guard y protección de LSA (`RunAsPPL`) en equipos de administración y servidores compatibles.
- Defender for Identity en DC, AD CS, AD FS y Entra Connect si hay licencia.
- Copias sin conexión o inmutables.

## Orden de endurecimiento sugerido

1. Inventario y limpieza de Tier 0, copias probadas. 2. LAPS y cuentas de administración separadas. 3. AD CS. 4. Cuentas de servicio y delegación. 5. Restricciones de inicio de sesión por nivel. 6. LDAP, NTLM y RC4 residual. 7. Protected Users y silos. 8. Detección continua.

## Fuentes

- https://learn.microsoft.com/windows-server/identity/ad-ds/tier-model
- https://learn.microsoft.com/windows-server/identity/ad-ds/plan/security-best-practices/best-practices-for-securing-active-directory
- https://learn.microsoft.com/windows-server/security/credentials-protection-and-management/protected-users-security-group
- https://learn.microsoft.com/windows-server/identity/laps/laps-scenarios-windows-server-active-directory
- https://learn.microsoft.com/windows-server/identity/ad-ds/ldap-signing y https://learn.microsoft.com/windows-server/identity/ad-ds/ldap-channel-binding
- https://learn.microsoft.com/defender-for-identity/security-posture-assessments/accounts
