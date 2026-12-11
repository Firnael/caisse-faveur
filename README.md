<img src="logo.png" alt="" width="96" align="right">

# Caisse Faveur

Addon WoW Forever : ce que rapportent les Caisses détournées et les Commissions d'artisan, et une
fenêtre pour acheter les commissions les plus rentables à l'hôtel des ventes.

## Fonctionnalités

- **Caisse détournée** : l'infobulle affiche la Faveur marchande qu'elle rapporte une fois scellée
  et rendue, ce qui la remplit, et la faveur par pièce d'or.
- **Caisse scellée** : l'infobulle affiche la Faveur marchande qu'elle rapporte. L'addon l'apprend
  la première fois qu'il voit une caisse de ce type remplie ou rendue. Avant ça, il affiche la
  fourchette du rang (par exemple ~5-10 pour une caisse d'apprenti).
- **Commission d'artisan** : l'infobulle affiche la réputation que donne sa quête.
- **Acheter des commissions** : toutes les commissions en vente, avec leur prix (la commission
  plus les objets que sa quête demande) et la réputation par pièce d'or. Filtres par rang, par
  zone, commissions déjà faites aujourd'hui ou déjà en sac. Un clic lance la recherche à l'HV.
  Les objets qui ne sont pas en vente à l'HV sont signalés.
  La fenêtre s'ouvre toute seule à côté de l'hôtel des ventes.
- **Acheter des caisses** (onglet « Caisses ») : les caisses en vente, avec le remplissage le moins
  cher et la Faveur par pièce d'or, et la caisse la moins chère pour un Reçu de livraison forgé.

## Prérequis

- **Auctionator** pour la fenêtre d'achat (les deux onglets) : il fournit les prix. Les infobulles marchent sans.

## Installation

1. Copier le dossier `CaisseFaveur` dans `<dossier du jeu>/_forever_/Interface/AddOns/`.
2. Relancer le jeu, ou `/reload` s'il tourne déjà.

## Commandes

| Commande | Effet |
|---|---|
| `/commissions` | Ouvre ou ferme la fenêtre d'achat, onglet Commissions |
| `/caisses` | Ouvre ou ferme la fenêtre d'achat, onglet Caisses |
| `/commissions debug` | Affiche le détail de chaque recherche à l'HV (sert au dépannage) |

## Origine

Une alternative légère à [Craftman's Helper](https://github.com/emsw0rth/craftmanshelper) (emsw0rth,
GPL-3.0) : la table des commissions (`Writs.lua`) reprend les données qu'il a rassemblées depuis
Wowhead et QuestieDB.

## Licence

GPL-3.0, comme Craftman's Helper dont viennent les données des commissions. Voir [LICENSE](LICENSE).
