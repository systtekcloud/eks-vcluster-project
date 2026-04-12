# Arquitectura GitOps - Multi-Entorno (EKS & Karpenter)

Este directorio contiene la infraestructura como código (Terraform) para desplegar y gestionar clústeres EKS en AWS de forma completamente autónoma desde GitLab CI/CD.

## Estructura del Proyecto

Para evitar el problema del "huevo y la gallina" (necesitar credenciales de AWS para crear los recursos que nos dan credenciales de AWS), el proyecto está dividido en dos grandes fases:

### 1. `01-bootstrap` (Minuto Cero)
Contiene la infraestructura de autenticación fundacional (**AWS IAM OIDC Provider**). 
Esta capa permite que GitLab CI/CD se conecte a nuestra cuenta de AWS asumiendo un rol temporal seguro, eliminando por completo la necesidad de usar Access Keys estáticas (larga duración) que puedan verse comprometidas.

**¿Cómo se usa? (Solo 1 vez en la vida del proyecto):**
1. Entra al directorio: `cd 01-bootstrap`
2. Copia el archivo de variables: `cp terraform.tfvars.example terraform.tfvars`
3. Ajusta `gitlab_project_path` con la ruta de tu proyecto.
4. Inicializa y aplica desde tu terminal local (usando tu perfil de AWS local, ej. `export AWS_PROFILE=devops`):
   ```bash
   terraform init
   terraform apply
   ```
5. Recoge el ARN del rol resultante (`gitlab_ci_role_arn`) y configúralo en GitLab CI/CD Data como variable de entorno `ROLE_ARN`.

### 2. `02-core-infra` (Uso Continuo por la Pipeline)
Contiene el ecosistema real del clúster (VPC, EKS, Karpenter, etc). 
A partir de este momento, **toda la ejecución de esta carpeta está delegada en la Pipeline de GitLab**.

Esta carpeta está diseñada para ser **Multi-Entorno**, dividiendo las variables por aislamientos lógicos y físicos (Terraform Workspaces):
- `environments/dev.tfvars` 
- `environments/pre.tfvars`
- `environments/pro.tfvars`

Dichas variables ajustan capacidades críticas (tamaños de red, límites de CPUs de Karpenter y tamaño de nodos).

## Pipeline CI/CD

El archivo `.gitlab-ci.yml` y sus sub-plantillas gobiernan el ciclo de vida de `02-core-infra`.

**Flujo en Ramas Secundarias y PRs:**
- Asume el entorno `dev`.
- Ejecuta validaciones de sintaxis.
- Realiza un `terraform plan` contra el estado de `dev` inyectando automáticamente `dev.tfvars`.
- Esto te permite validar si tus cambios de infraestructura son correctos antes de fusionar.

**Flujo en Ramas Principales (`pre` o `main`):**
- Asume temporalmente que vas a desplegar a dicho entorno.
- Ejecuta `terraform plan` y lo muestra visualmente en GitLab.
- **Pausa la ejecución (Aprobación Manual):** El paso `terraform apply` queda bloqueado esperando que un humano pulse "Play" en la interfaz gráfica, confirmando que el `plan` ha sido revisado y los nodos no explosionarán.

## Notas importantes
- El estado de la infraestructura principal (`02-core-infra`) se almacena remotamente y de forma encriptada en un **bucket S3**, respaldado por DynamoDB para evitar colisiones.
- El uso nativo de espacios de trabajo (`terraform workspace`) en la pipeline asegura que las redes o nodos creados en un entorno (`dev`) jamás afecten o pisen a los de los demás (`pro`).
