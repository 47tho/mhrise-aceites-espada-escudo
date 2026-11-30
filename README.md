# Aceites de Espada y escudo (MHGU) para Monster Hunter Rise: Sunbreak

Trae a Rise los aceites de la Espada y escudo de **Monster Hunter Generations Ultimate**, con una rueda radial para elegirlos desde el mando. Es un script Lua para REFramework.

**Descarga:** [Nexus Mods](https://www.nexusmods.com/monsterhunterrise/mods/4138) · [Releases de GitHub](https://github.com/47tho/mhrise-aceites-espada-escudo/releases)

*English summary below.*

## Aceites

| Aceite | Efecto |
|---|---|
| **Afinidad** | +20 % de probabilidad de crítico |
| **Destructor** | Tambaleo y rotura de partes x1,15 |
| **Resistencia** | Agota antes al monstruo y añade aturdimiento (KO) a los cortes de espada en la cabeza, con su efecto visual. El efecto aparece después del primer golpe de escudo a la cabeza de cada misión, porque el mod lo copia de ese golpe |
| **Precisión** | Ojo mental: tus golpes no rebotan |
| **Caos** | Se activa con la técnica de seda **Aceite destructor** de Rise. Mientras dura tienes los efectos de los cuatro aceites, y el aceite normal que tengas activo **se duplica** (por ejemplo, +40 % de afinidad) |

- 5 aceites de cada tipo por misión. Cada uno dura 1 minuto.
- Solo puede haber un aceite normal activo a la vez, más el del caos.
- Solo con Espada y escudo.
- Al aplicar un aceite con el arma desenfundada, el cazador hace la animación de la técnica Aceite destructor. No gasta cordóptero ni activa el aceite del caos. Con el arma enfundada, el aceite se aplica sin animación. Esto se puede cambiar en el panel.

## Controles

| | Mando | Teclado |
|---|---|---|
| Abrir o cerrar la rueda | LB + clic del stick derecho | F5 |
| Elegir aceite | Stick derecho (arriba afinidad, derecha destructor, abajo resistencia, izquierda precisión) | Flechas |
| Aplicar | A | Enter |
| Cerrar | B | Retroceso |

Mientras la rueda está abierta, el stick derecho no mueve la cámara. El aceite activo y el del caos se muestran a la izquierda de la pantalla, con un anillo que indica el tiempo que queda.

## Requisitos

- Monster Hunter Rise: Sunbreak (PC, Steam)
- [REFramework](https://github.com/praydog/REFramework-nightly/releases) para MHRise

## Instalación

1. Instala REFramework.
2. Copia la carpeta `reframework` de este mod en la carpeta del juego (donde está `MonsterHunterRise.exe`). También puedes instalar el `.zip` con Fluffy Mod Manager.
3. El script queda en `reframework\autorun\Aceites Espada y Escudo.lua`.

## Configuración

Abre el menú de REFramework (tecla Insert por defecto) y entra en **Script Generated UI → Aceites (Espada y escudo)**. Desde ahí puedes:

- cambiar la tecla y los botones del mando;
- ajustar los usos, la duración y la potencia de cada aceite;
- consultar el diagnóstico y generar un informe (`reframework\data\aceites_ss_informe.json`) por si algo no funciona.

La configuración se guarda en `reframework\data\aceites_ss.json`.

## Notas

- Los efectos solo se aplican a tu cazador.
- Se ha probado contra el muñeco de la sala de entrenamiento. El aceite resistencia aún no se ha comprobado a fondo contra monstruos.
- Los nombres internos del juego que usa el script (el cálculo de daño y la detección del jugador) se tomaron como referencia del mod de código abierto [MHR Overlay](https://github.com/GreenComfyTea/MHR-Overlay) de GreenComfyTea.

---

## English summary

Brings the Sword and Shield oils from *MH Generations Ultimate* to *MH Rise: Sunbreak* as a REFramework Lua script:

- **Affinity oil:** +20 % affinity.
- **Destroyer oil:** part and flinch damage x1.15.
- **Stamina oil:** exhaust, plus KO on sword hits to the head.
- Each oil lasts 1 minute.
- Applying an oil with your weapon drawn plays the Destroyer Oil Silkbind animation. It doesn't use a Wirebug or trigger the Chaos Oil.
- **Precision oil:** Mind's Eye, so your attacks don't bounce.
- **Chaos oil:** triggered by Rise's Destroyer Oil Silkbind. It grants all four effects and doubles the active oil.

Download: [Nexus Mods](https://www.nexusmods.com/monsterhunterrise/mods/4138).

Open the radial menu with **LB + right stick click** (F5 on keyboard), pick an oil with the right stick and apply it with A. Requires REFramework. The interface is in Spanish.

## Licencia

MIT. Consulta [LICENSE](LICENSE).
