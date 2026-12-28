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
   - **R** e o número (por exemplo, **R2**), para recuperar um programa que não abre;
   - **A**, para ler a lista de novo;
   - **S**, para sair.

Não precisa de administrador. Cada programa é baixado da sua própria página de releases. Antes de instalar, o arquivo é conferido pelo SHA-256. Depois roda o "Instalar <programa>.cmd" que vem dentro do zip do programa. É a mesma instalação feita à mão.

## Recuperar

Use quando um programa instalado não abre mais, por exemplo porque o antivírus tirou arquivos dele. O instalador:

1. baixa e confere a última versão antes de mexer em qualquer coisa;
2. pede para fechar o programa, se ele estiver aberto (nunca fecha sozinho);
3. manda só o programa antigo para a Lixeira do Windows. Ficam o login, a unidade, o tema, o registro, as gravações e os atalhos;
4. instala de novo, na mesma pasta, e só diz "Recuperado" se todos os arquivos estiverem no lugar.

Se algo impedir (sem internet, sem espaço, Lixeira desligada, versão instalada mais nova que a publicada), ele para antes de remover e diz o motivo. Se parar depois, diz o que já foi para a Lixeira e o que ficou. Se os arquivos sumirem de novo, foi o antivírus: avise o responsável.

## Lista de programas

O menu é montado a partir do `programas.json` deste repositório. Um programa novo entra no menu de todos assim que for incluído nesse arquivo, sem trocar o instalador. Se o GitHub não responder, o instalador usa a cópia do `programas.json` que vem no zip.

Este repositório não guarda dados: tem só o instalador e a lista.
