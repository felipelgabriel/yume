<p align="center">
  <img src="Yume/Assets.xcassets/AppIcon.appiconset/yume-256.png" width="140" alt="Ícone do Yume">
</p>

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-escuro.png">
    <img src="docs/logo-claro.png" width="260" alt="Yume">
  </picture>
</h1>

<p align="center">Um cliente nativo do YouTube Music para macOS, feito em SwiftUI.</p>

<p align="center"><b>Português</b> · <a href="README.en.md">English</a></p>

<p align="center">
  <a href="https://github.com/felipelgabriel/yume/releases/latest/download/Yume.dmg"><b>Baixar o Yume.dmg</b></a>
</p>

![Tela inicial do Yume](docs/inicio.png)

## O que ele faz

- **Sua conta e sua biblioteca:** playlists, artistas, álbuns, músicas curtidas, histórico e músicas enviadas.
- **Mesmo áudio do site:** a música toca no player oficial do YouTube Music, e o app mostra o formato recebido.
- **Tocando agora:** capa ou vídeo, letra, fila e detalhes da música.
- **Painel lateral:** fila, letra e músicas relacionadas sempre à mão, com largura ajustável: arraste a borda.
- **Busca** com filtros, aleatório, repetir, curtir e criar playlists.
- **Playlists:** salve as da plataforma, deixe de seguir ou exclua as suas, sempre com confirmação antes de remover.
- **Miniplayer** flutuante.
- **Widget** para a mesa, em dois tamanhos, com a música atual e os controles.
- **Atualizações** pelo próprio app, com as novidades de cada versão.
- **Aparência:** modo claro, escuro ou do sistema, e cor de destaque à escolha.
- **Português e inglês:** o app segue o idioma do Mac.

![Busca no Yume](docs/busca.png)

## Instalação

Requer **macOS 26 ou mais recente**. Funciona em Macs com Apple Silicon e Intel.

1. Baixe o [`Yume.dmg`](https://github.com/felipelgabriel/yume/releases/latest/download/Yume.dmg) e abra-o.
2. Arraste o **Yume** para a pasta **Applications**.
3. Abra o Yume e clique em **Entrar com o Google**.

### Widget

Com o Yume já aberto uma vez, clique com o botão direito na mesa, escolha **Editar Widgets** e procure por **Yume**. Os controles funcionam enquanto o app estiver aberto.

### Atualizações

A partir da versão 0.3, o Yume busca versões novas uma vez por dia. Em **Ajustes → Atualização** você vê as novidades e atualiza com um clique, ou deixa a instalação automática. Cada versão é assinada, e o app recusa arquivos alterados. Quem usa a 0.2 ou anterior precisa baixar o DMG uma última vez.

### Se o macOS bloquear a abertura

O app não é notarizado pela Apple, então o macOS pode avisar que não conseguiu verificá-lo. Para liberar:

1. Tente abrir o Yume uma vez e feche o aviso.
2. Vá em **Ajustes do Sistema → Privacidade e Segurança**.
3. Role até a mensagem sobre o Yume e clique em **Abrir Mesmo Assim**.

## Atalhos

| Atalho | Ação |
| --- | --- |
| ⌘P | Reproduzir ou pausar |
| ⌘→ / ⌘← | Próxima / anterior |
| ⌘↑ / ⌘↓ | Aumentar / diminuir o volume |
| ⌘F | Buscar |
| ⌘[ / ⌘] | Voltar / avançar |
| ⇧⌘M | Miniplayer |
| ⌘, | Ajustes |

## Privacidade

O login é feito na página do Google, aberta dentro do app. O Yume não vê sua senha e não tem servidor próprio: ele conversa com o YouTube Music, com os endereços do Google que o site usa e com o GitHub, para buscar atualizações. A sessão fica guardada no seu Mac.

## Limitações

- Não baixa músicas para ouvir offline.
- Não remove anúncios. Em contas sem Premium eles aparecem como no site.
- Depende do funcionamento interno do YouTube Music; mudanças no site podem exigir atualização do app.

## Compilar

Requer o Xcode 26 ou mais recente.

```bash
git clone https://github.com/felipelgabriel/yume.git
cd yume
open Yume.xcodeproj
```

Escolha o esquema **Yume** e pressione ⌘R. Pelo terminal:

```bash
xcodebuild -project Yume.xcodeproj -scheme Yume -configuration Release build
```

Os testes (⌘U) incluem verificações no site real, sem login e com volume zero, por isso precisam de internet.

## Publicar uma versão

Escreva as novidades em `notas/0.4.md` e, em inglês, em `notas/0.4.en.md`, uma por linha, e rode:

```bash
scripts/publicar.sh preparar 0.4
```

Teste, faça o commit e publique com `scripts/publicar.sh enviar 0.4`. A assinatura usa a chave `yume`, guardada nas Chaves do Mac de quem publica.

## Estrutura

| Pasta | Conteúdo |
| --- | --- |
| `Yume/Core` | Player oficial, ponte com a página, leitura dos dados e estado do app |
| `Yume/Views` | Telas e componentes em SwiftUI |
| `YumeWidget` | Widget da mesa |
| `Shared` | Código e traduções usados pelo app e pelo widget |
| `YumeTests` | Testes de leitura, reprodução e aparência |
| `scripts`, `notas` | Publicação e novidades de cada versão |
| `dist` | Instalador |

## Aviso

As atualizações usam o [Sparkle](https://sparkle-project.org), de código aberto (licença MIT).

Projeto independente, sem vínculo com Google ou YouTube. YouTube Music é marca do Google LLC. As músicas, os artistas e as capas nas imagens são fictícios.
