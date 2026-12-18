# Instalar Programas

Instala ou atualiza, sempre para a versão mais recente, os programas do CDR Extrema:

| Programa | O que é |
|---|---|
| QueueFlow | Gestão de filas e atendimentos |
| Central Armazém | Análises para a liderança do armazém |

## Como usar

1. Na página **Releases** deste repositório, baixe **InstalarProgramas.zip** da última versão.
2. Clique com o botão direito no zip e escolha **Extrair tudo**.
3. Na pasta extraída, dê dois cliques em **Instalar Programas.cmd**.
4. Escolha uma opção no menu:
   - o **número** de um programa, para instalar ou atualizar só ele;
   - **T**, para instalar ou atualizar todos os que precisam;
   - **A**, para ler a lista de novo;
   - **S**, para sair.

Não precisa de administrador. Cada programa é baixado da sua própria página de releases. Antes de instalar, o arquivo é conferido pelo SHA-256. Depois roda o "Instalar <programa>.cmd" que vem dentro do zip do programa. É a mesma instalação feita à mão.

## Lista de programas

O menu é montado a partir do `programas.json` deste repositório. Um programa novo entra no menu de todos assim que for incluído nesse arquivo, sem trocar o instalador. Se o GitHub não responder, o instalador usa a cópia do `programas.json` que vem no zip.

Este repositório não guarda dados: tem só o instalador e a lista.
