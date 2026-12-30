# Coffinate · barra dei menu

**Sceglierei A2. Tra i tre finalisti iniziali vince G1.** A 18 px la cosa più facile da riconoscere è lo spazio triangolare tra la cassa e il coperchio. Funziona anche quando si vede solo l’icona aperta, senza timer.

![Le sette coppie a 18 e 36 px su fondo chiaro e scuro](astra/preview/confronto.png)

Apri [compare.html](compare.html) in locale e scegli una riga. Clicca sull’icona per passare da aperta (Mac sveglio) a chiusa (il Mac può dormire).

Gli SVG sono in [now](now) per 0, [gemini](gemini) per G1–G2 e [astra](astra) per A1–A4. Ogni coppia ha un file `open` e un file `closed`. Per esempio, A2 corrisponde a [2-open.svg](astra/2-open.svg) e [2-closed.svg](astra/2-closed.svg).

## I tre finalisti

- **0 · Attuale.** La sagoma verticale con la croce è quella che identifica meglio una bara. Da aperta, però, la parte piena a sinistra sembra una seconda bara. A 18 px il sottile spazio tra le due sagome spiega poco del movimento. Cambia anche la larghezza, da 16 a 22 pt.
- **G1 · Profilo.** Lo stato si legge subito dalla diagonale del coperchio. La cassa piena rafforza l’idea di attività. Il coperchio sembra un po’ corto rispetto alla base e la croce da 1,2 pt nella versione chiusa si indebolisce a 1×.
- **G2 · Tre quarti.** A 36 px ha la profondità migliore. A 18 px lo spigolo interno si confonde con il bordo e il profilo esterno rimane identico nei due stati. Senza la croce, la versione aperta può sembrare una scatola.

## Le quattro proposte

- **A1 · Battente.** Il coperchio pieno ruota verso destra e porta con sé la croce. A sinistra resta un contorno interrotto. È la scelta più vicina a 0.
- **A2 · Alzata.** Coperchio più lungo che in G1, estremità arrotondate, croce da 1,5 pt sul fianco. La croce rimane visibile in entrambi gli stati, in negativo quando il Mac è sveglio.
- **A3 · Incasso.** Una sola cavità piena sostituisce le linee interne di G2. Il bordo continuo separa il fondo dalla parete. Resta la meno esplicita sul movimento.
- **A4 · Doppio piano.** Combina il coperchio sollevato con la vista di tre quarti. L’apertura è evidente, ma senza la croce la forma può ricordare uno scanner.

**Perché A2.** Rispetto a G1 il coperchio copre meglio la lunghezza della cassa e la croce regge meglio a 1×. Rispetto ad A1 si sacrifica un po’ della sagoma classica in cambio di uno stato più facile da leggere al primo sguardo.

## Verifica

Tutti gli SVG A1–A4 misurano 22 × 18 pt, con nero su trasparenza e tratti da 1,45 o 1,5 pt. Il [foglio comparativo](preview/confronto.png) usa NSImage e AppKit a 18 e 36 px. La riga chiara mostra le icone isolate, la scura simula il timer accanto all’icona aperta. Per rigenerarlo, eseguire `swift preview/proof.swift` dalla cartella `astra`.
