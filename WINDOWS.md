# Leafole PDS no Windows (execução nativa)

Este documento descreve como executar o **Leafole PDS** nativamente no Windows 10/11, sem WSL e sem Docker Desktop.

O Leafole PDS é uma distribuição em evolução baseada no PDS oficial do Bluesky (AT Protocol), mantida no contexto deste fork pela Leafole Labs. O objetivo é preservar compatibilidade com o ecossistema AT Protocol e com o comportamento do PDS original, reduzindo dependências específicas de Linux.

> Status: **experimental**. Valide em ambiente de teste antes de uso em produção.

## O que já funciona (validado neste fork)

- Instalação de dependências Node.js no Windows (`pnpm install` no diretório `service/`).
- Geração de configuração/secrets via script PowerShell.
- Inicialização nativa do serviço com Node.js.
- Endpoint de saúde respondendo localmente: `GET /xrpc/_health`.
- Persistência local em SQLite no diretório de dados configurado.

## Pré-requisitos

- Windows 10 ou Windows 11.
- Node.js 20+ (recomendado: Node.js 24 LTS, mesma linha usada pelo container oficial).
- pnpm (recomendado; o projeto usa `pnpm-lock.yaml`).
- Git (opcional, para clonar o repositório).

Verifique:

```powershell
node -v
pnpm -v
```

## Instalação (local / nativa)

No diretório do repositório:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\windows\install.ps1 -Hostname localhost
```

Para um servidor com hostname público:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\windows\install.ps1 -Hostname pds.seu-dominio.com -DataDir C:\leafole-pds\data
```

O script:

- cria o diretório de dados;
- instala dependências do `service/` (se necessário);
- gera `PDS_JWT_SECRET`, `PDS_ADMIN_PASSWORD` e `PDS_PLC_ROTATION_KEY_K256_PRIVATE_KEY_HEX`;
- grava `pds.env` com `PDS_INVITE_REQUIRED=true` (obrigatório para servidores expostos à internet).

## Iniciar o servidor

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\windows\start.ps1 -EnvFile C:\leafole-pds\data\pds.env
```

Teste de saúde:

```powershell
Invoke-WebRequest http://localhost:3000/xrpc/_health
```

Para parar: `Ctrl+C` no terminal do servidor.

## Configuração

O arquivo `pds.env` gerado contém os caminhos e segredos. Modelo de referência: `sample.windows.env`.

Observações:

- Use caminhos absolutos do Windows em `PDS_DATA_DIRECTORY` e `PDS_BLOBSTORE_DISK_LOCATION`.
- `localhost` ativa `PDS_DEV_MODE=true` apenas para testes locais. **Não use modo dev em servidor público.**
- Para produção pública, configure hostname real, DNS, TLS/proxy reverso e firewall.

## Segurança (importante)

- **Não desative códigos de convite em um PDS exposto à internet.** Isso permite criação automatizada de contas em massa (spam/bots) e pode causar bloqueio/throttling pelo ecossistema.
- Mantenha `PDS_INVITE_REQUIRED=true`.
- Não exponha `PDS_ADMIN_PASSWORD`.
- Não publique `pds.env`.

## Limitações conhecidas (nesta etapa)

- Não há instalador `.msi/.exe` ainda.
- Não há execução como serviço do Windows (NSSM/SC/Task Scheduler) automatizada neste fork ainda.
- O fluxo oficial de produção do repositório upstream continua focado em Linux + Docker + Caddy.
- A compatibilidade de rede/federação em Windows depende também de DNS/TLS/rede corretos no ambiente do operador.
- O pacote `@atproto/pds` é consumido como dependência upstream; correções específicas podem exigir upstream ou patch controlado.

## Próximos passos recomendados

1. Adicionar execução como serviço do Windows (com recuperação automática).
2. Adicionar scripts de backup/restore para Windows.
3. Validar fluxo completo com domínio real + TLS + federação.
4. Empacotar instalação (`.exe/.msi`) após validação funcional.
5. Automatizar testes de fumaça no Windows (CI).
