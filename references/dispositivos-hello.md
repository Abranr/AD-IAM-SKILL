# Dispositivos, PRT y Windows Hello para empresas

Para decidir cómo unir los equipos, entender el inicio de sesión único y desplegar Hello. Verificado en Learn el 2026-12-22.

## Tipo de unión

| | Unido a Entra | Híbrido | Registrado |
|--|---------------|---------|------------|
| Para | Equipos nuevos de la empresa | Equipos existentes que dependen de GPO o cuenta de equipo en AD | Personales |
| Quién valida el inicio en Windows | Entra | AD | La cuenta local o personal |
| Administración | Intune | GPO, Intune o ambos | Intune limitado |
| Acceso a recursos de AD | Sí, con visibilidad de un DC | Sí | No por Kerberos |

Equipos nuevos: unidos a Entra. El híbrido es una etapa, no un destino: exige ver un DC en el alta y mantiene dos sistemas. Un equipo unido a Entra **sí** accede a archivos e impresoras de AD con la cuenta sincronizada; lo que pierde es la GPO y la autenticación por cuenta de equipo.

## Token de actualización principal (PRT)

Es lo que da inicio único: Entra lo entrega al agente de Windows y sirve para pedir los demás tokens.

- Dura 90 días y se renueva mientras se usa; Windows lo renueva cada 4 horas.
- Ligado al dispositivo con claves en el TPM. **Sin TPM se puede robar**: exige TPM 2.0.
- Lleva MFA si se inició con Hello, y esa marca se renueva con él. Con contraseña, solo tras una MFA interactiva.
- Se invalida al deshabilitar o borrar al usuario **o el dispositivo**, y al cambiar la contraseña con la que se obtuvo.
- En híbrido se emite después de entrar en Windows y puede fallar en silencio.

En una baja o un robo: deshabilita la cuenta, revoca sesiones y **deshabilita el dispositivo**. `Invoke-IAMBaja.ps1` lo hace con `-DeshabilitarDispositivos`.

### Diagnóstico

```powershell
dsregcmd /status
```

| Campo | Debe decir | Si no |
|-------|-----------|-------|
| `AzureAdJoined` | YES | Registro pendiente: SCP, sincronización del equipo o proxy |
| `DomainJoined` | YES en híbrido | — |
| `TpmProtected` | YES | Claves en software |
| `AzureAdPrt` | YES | Sin inicio único: ver *Attempt Status* |
| `OnPremTgt`, `CloudTgt` | YES con confianza Kerberos en la nube | Falta el objeto o la directiva |

Ejecútalo como el **usuario**, sin elevar, para ver el PRT.

## Windows Hello para empresas

| Modelo | Exige | Cuándo |
|--------|-------|--------|
| **Kerberos en la nube** | Objeto de Entra Kerberos en AD | El recomendado: sin PKI |
| Clave | Certificados en los DC | Heredado |
| Certificado | PKI con inscripción a usuarios | Si hace falta certificado, p. ej. RDP con credenciales |

### Desplegar Kerberos en la nube

1. Instala `AzureADHybridAuthenticationManagement` y crea el objeto con `Set-AzureADKerberosServer`: es un **cambio en AD** y pide permisos altos en los dos lados.
2. Comprueba con `Get-AzureADKerberosServer` que `KeyVersion` y `CloudKeyVersion` coincidan.
3. Activa por GPO o Intune *Usar confianza en la nube para la autenticación local*. Si está activa la de certificado, manda ella.
4. Piloto. En híbridos, el primer inicio necesita ver un DC.

Límites:

- El objeto `CN=AzureADKerberos,OU=Domain Controllers` parece un RODC sin servidor: es normal, no lo borres ni lo trates como intruso.
- **No sirve para cuentas con privilegios** integradas en AD, a propósito. No relajes su directiva de replicación de contraseñas: usa tarjeta o certificado para Tier 0.
- No admite *Ejecutar como* ni RDP con credenciales escritas; sí con Remote Credential Guard.
- Con la contraseña caducada, no se entra a recursos locales.

### Rotar su clave

`krbtgt_AzureAD` **no** se rota con los scripts de krbtgt: solo con `Set-AzureADKerberosServer -RotateServerKey`, que la actualiza en ambos lados. Mismo calendario que krbtgt, una vez cada 24 horas como máximo; dos rotaciones para retirar la anterior.

## Azure Files con identidad

| Origen | Para |
|--------|------|
| AD DS local | Equipos unidos a AD |
| Entra Kerberos | Equipos unidos a Entra o híbridos, sin ver un DC |

Los permisos son dos capas: rol de Azure sobre el recurso compartido y ACL de NTFS dentro. Falla si falta cualquiera. Comprueba que la cuenta de almacenamiento use AES-256: ver RC4 en [kerberos-cuentas-servicio](kerberos-cuentas-servicio.md).

## Limpieza de dispositivos

1. Lista los de más de 90 días sin actividad (`approximateLastSignInDateTime`).
2. Deshabilita; espera 30 días.
3. Antes de eliminar, guarda la **clave de BitLocker**: se borra con el objeto.
4. En híbridos, retira primero el equipo en AD: si no, vuelve a sincronizarse. No elimines los de Autopilot.

## Fuentes

- [Token de actualización principal](https://learn.microsoft.com/entra/identity/devices/concept-primary-refresh-token)
- [Confianza Kerberos en la nube](https://learn.microsoft.com/windows/security/identity-protection/hello-for-business/deploy/hybrid-cloud-kerberos-trust)
- [Clave de Entra Kerberos](https://learn.microsoft.com/entra/identity/authentication/configure-microsoft-entra-kerberos-trust)
