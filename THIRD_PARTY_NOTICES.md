# What Ridge uses from others

The [MIT licence](LICENSE) covers Ridge's own code, texts and drawings. Everything below belongs to somebody else and has its own terms.

## In the app

| What | Whose it is and the terms |
| --- | --- |
| Literata and Hanken Grotesk, the fonts | SIL Open Font License 1.1. The licence texts are in [assets/fonts](assets/fonts/). The iPhone widgets carry smaller versions called Ridge Serif and Ridge Sans, made by [tools/generate_ios_widget_fonts.py](tools/generate_ios_widget_fonts.py) and under the same licence. The name on the welcome page is drawn from outlines of Literata, kept in [ridge_word_outlines.dart](lib/ui/landscape/ridge_word_outlines.dart). |
| Phosphor, the icons | [Phosphor Icons](https://phosphoricons.com), MIT licence, from the package `phosphor_icons`. |
| The shape of Table Mountain | Traced by [tools/generate_table_mountain.py](tools/generate_table_mountain.py) from [Terrain Tiles on AWS](https://registry.opendata.aws/terrain-tiles/). SRTM elevation data courtesy of the U.S. Geological Survey. |
| Flutter and the packages | Listed with their versions in [pubspec.lock](pubspec.lock). The app shows their licences under **About Ridge**, **Open source licences**. |
| Gradle Wrapper | [Apache License 2.0](https://github.com/gradle/gradle/blob/v9.5.0/LICENSE). Only used to build the Android app. |

## Fetched while the app runs

| What | Whose it is and the terms |
| --- | --- |
| The map | © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), under the [Open Database License](https://opendatacommons.org/licenses/odbl/1-0/). The pictures of the map come from OpenStreetMap's own servers, which have a [usage policy](https://operations.osmfoundation.org/policies/tiles/). Ridge keeps to it. If you publish an app of your own, read it first, and give your app its own name in `lib/api/maps/map_service.dart`. |
| Address search in the trip planner | [Photon](https://photon.komoot.io/), run by komoot, with data from OpenStreetMap. |
| The weather | [Open-Meteo](https://open-meteo.com/), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Its free service is for [non-commercial use](https://open-meteo.com/en/terms) only, so an app that earns money needs a plan of its own. Ridge puts the forecast into its own words. |

## What belongs to UCT

UCT's name, its pages, guides, timetables, maps and pictures belong to the University of Cape Town or to the people who made them. Ridge shows them with their source and gives nobody any rights to them. The same goes for the names Amathuba, UCT Mobile and Jammie Shuttle.

The bus in the app was drawn for Ridge after photographs of UCT's own buses. The lettering "UCT Shuttle" on its side is UCT's.

CampusM, Brightspace, Microsoft Outlook, Primo and LibCal belong to their owners. Ridge names them because it works with them, and none of them has anything to do with Ridge.

## Data you can add yourself

This repository has no copies of UCT's data. If you build Ridge yourself, you can put files with these names into `assets/data`, and the app falls back on them when it can't load anything. Git ignores them. They stay under the terms of their owners, so don't publish them without permission.

| File | What is in it |
| --- | --- |
| `pocket_guide.json`, `services.json`, `campus_maps.json` | Guides, services and map places from UCT's CampusM |
| `shuttles.json` | UCT's [Jammie timetables](https://uct.ac.za/students/services-transport-parking-uct-shuttle/route-maps-timetables) |
