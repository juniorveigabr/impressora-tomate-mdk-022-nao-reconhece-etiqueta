# Impressora Tomate MDK-022 não reconhece a etiqueta (pisca vermelho 2 vezes): como resolver

Programa **gratuito** para Windows que resolveu este defeito na impressora térmica de etiquetas **Tomate MDK-022**:

- a impressora **só calibra a etiqueta 10x15** e **não reconhece mais** etiquetas menores (60x40 / 6x4, 10x5, 50x30...);
- ao segurar o FEED para calibrar, ela puxa etiquetas, **para no meio de uma** e a luz **pisca vermelho 2 vezes**;
- imprime **fora do lugar** (cortando entre duas etiquetas) e depois **cospe várias etiquetas em branco**;
- o rolo funcionava antes e parou depois de trocar para o rolo 10x15;
- reset de fábrica, calibração, limpeza do sensor e configuração do driver **não resolveram**.

> ⚠️ Programa **não oficial**, feito por um usuário, sem ligação com a Tomate. Funcionou em uma MDK-022 em dezembro de 2026;
> não há garantia de que funcione em todas. Ele não altera o firmware: só manda o ajuste do sensor que a própria
> impressora aceita.

## ⬇️ Baixar

**[Clique aqui para baixar o programa (.zip)](../../releases/latest)** → arquivo `Programa-Impressora-de-Etiquetas.zip`.

1. Clique com o botão direito no `.zip` → **Extrair tudo**.
2. Na pasta extraída, dois cliques em **Abrir Impressora de Etiquetas.bat**.
3. Se o Windows mostrar "O Windows protegeu o computador": **Mais informações** → **Executar assim mesmo**.

Não precisa instalar nada (funciona no Windows 10 e 11). A impressora precisa estar **ligada no cabo USB**.

![Tela inicial do programa](imagens/tela-inicial.png)

## Como usar

1. Coloque o rolo na impressora.
2. No programa, clique em **Configurar** no rolo que você colocou.
3. Siga o passo a passo da tela: ele manda o ajuste, pede para **desligar e ligar** a impressora e para **segurar o
   FEED por 3 segundos**. No final imprime uma etiqueta de teste.
4. Saiu certo? Clique em **Saiu certo**: o programa guarda a configuração daquele rolo.
   Saiu errado? Clique em **Saiu errado**: ele tenta outra força do sensor sozinho.

![Passo a passo](imagens/passo-a-passo.png)

Seu rolo é de outro tamanho? Clique em **+ Novo rolo** e informe largura, altura e o espaço entre as etiquetas (em mm).

![Teste final](imagens/teste-final.png)

## O que causa o defeito

A impressora acha o começo de cada etiqueta por um **sensor de luz** que enxerga o espaço entre uma etiqueta e outra.
Nos rolos de **papel de fundo branco** (opaco), a luz que atravessa é pouca, e o sensor deixa de ver o espaço.
O rolo **10x15** costuma ter o fundo **transparente**, que deixa passar muita luz; por isso ele continua funcionando.

A solução é **aumentar a força da luz do sensor** (comando `SET GAP 15` da linguagem TSPL da impressora) e,
o ponto que faz toda a diferença, **desligar e ligar a impressora antes de calibrar**: o ajuste só passa a valer
depois de reiniciar. Mandar o ajuste e calibrar na mesma ligada não muda nada.

O ajuste fica gravado **na impressora**: depois de feito, vale em qualquer computador.

## Para quem entende de informática

- A impressora fala **TSPL** (e ESC/POS). O programa manda os comandos direto pela USB (sem passar pelo driver do
  Windows), usando a interface padrão de impressora USB (`GUID_DEVINTERFACE_USBPRINT`), procurando o dispositivo
  `VID_0483&PID_5720`.
- Sequência que resolveu: com a impressora recém-ligada, enviar `SET GAP 15\r\n`; desligar e ligar; segurar FEED 3 s
  (calibração); imprimir.
- A MDK-022 ignora a maioria dos comandos de mídia (`GAP 0`, `SET GAP OFF`, `BLINE`, `LIMITFEED`, `AUTODETECT`,
  `GAPDETECT`) e só aceita comandos logo depois de ligada.
- No autoteste (comando `SELFTEST`), o campo `PaperLen` mostra a última medida aprendida; se ele não muda depois de
  calibrar, a calibração não terminou.
- Código: [`Programa Impressora de Etiquetas/impressora-etiquetas.ps1`](Programa%20Impressora%20de%20Etiquetas/impressora-etiquetas.ps1)
  (PowerShell + Windows Forms, sem dependências). Predefinições dos rolos em `rolos.csv`.
  Teste sem impressora: `powershell -ExecutionPolicy Bypass -File impressora-etiquetas.ps1 -Simular`.

## Licença

MIT: use, copie e modifique à vontade.
