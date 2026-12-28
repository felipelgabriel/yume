#!/bin/zsh
# Prepara e publica uma versão que os Yume instalados recebem em Ajustes → Atualização.
#   scripts/publicar.sh preparar 0.4   usa notas/0.4.md e notas/0.4.en.md e gera dist/Yume.dmg e dist/appcast.xml
#   scripts/publicar.sh enviar 0.4     depois do commit: envia o código e cria a versão no GitHub
# A assinatura usa a chave "yume" das Chaves do Mac. Sem ela, os apps instalados recusam a atualização.
set -euo pipefail
cd "${0:A:h}/.."
acao=${1:-} v=${2:-}
[[ $acao == (preparar|enviar) && $v == <->.<->(|.<->) ]] || { sed -n '3,4p' "$0"; exit 1; }
notas=notas/$v.md ingles=notas/$v.en.md proj=Yume.xcodeproj/project.pbxproj repo=felipelgabriel/yume
[[ -s $notas && -s $ingles ]] || { echo "Escreva as novidades em $notas e $ingles"; exit 1; }

if [[ $acao == preparar ]]; then
  atual=$(sed -n 's/.*"MARKETING_VERSION" = "\(.*\)";/\1/p' $proj | head -1)
  build=$(sed -n 's/.*"CURRENT_PROJECT_VERSION" = "\(.*\)";/\1/p' $proj | head -1)
  if [[ $atual != $v ]]; then
    build=$((build + 1))
    sed -i '' -e "s/\"MARKETING_VERSION\" = \".*\"/\"MARKETING_VERSION\" = \"$v\"/" -e "s/\"CURRENT_PROJECT_VERSION\" = \".*\"/\"CURRENT_PROJECT_VERSION\" = \"$build\"/" $proj
  fi
  dados=${DADOS:-$PWD/build/publicar}
  xcodebuild -project Yume.xcodeproj -scheme Yume -configuration Release -derivedDataPath "$dados" -destination "platform=macOS,arch=arm64" -quiet build
  app=$dados/Build/Products/Release/Yume.app
  codesign --verify --strict --deep "$app"
  raiz=$(mktemp -d)
  ditto "$app" "$raiz/Yume.app"; ln -s /Applications "$raiz/Applications"
  hdiutil create -quiet -volname Yume -srcfolder "$raiz" -fs HFS+ -format UDZO -ov dist/Yume.dmg
  hdiutil verify -quiet dist/Yume.dmg
  assinatura=$("$dados/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update" --account yume dist/Yume.dmg)
  cat > dist/appcast.xml <<X
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Yume</title>
    <item>
      <title>Yume $v</title>
      <pubDate>$(LC_ALL=C date "+%a, %d %b %Y %H:%M:%S %z")</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$v</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <description xml:lang="en" sparkle:format="plain-text"><![CDATA[$(<$ingles)]]></description>
      <description xml:lang="pt-BR" sparkle:format="plain-text"><![CDATA[$(<$notas)]]></description>
      <enclosure url="https://github.com/$repo/releases/download/v$v/Yume.dmg" $assinatura type="application/octet-stream"/>
    </item>
  </channel>
</rss>
X
  xmllint --noout dist/appcast.xml
  echo "Pronto: Yume $v ($build). Teste, faça o commit e rode: scripts/publicar.sh enviar $v"
else
  [[ -z $(git status --porcelain) ]] || { echo "Há mudanças sem commit."; exit 1; }
  grep -q "<sparkle:shortVersionString>$v<" dist/appcast.xml || { echo "Rode antes: scripts/publicar.sh preparar $v"; exit 1; }
  git push origin main
  gh release create "v$v" dist/Yume.dmg dist/appcast.xml --repo $repo --target "$(git rev-parse HEAD)" --title "Yume $v" --notes "$(<$notas)"$'\n\n**English**\n\n'"$(<$ingles)"
fi
