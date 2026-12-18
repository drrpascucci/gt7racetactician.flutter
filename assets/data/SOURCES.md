# Data sources

GT7 telemetry carries the car (`carCode`) but no track id. These lists give
names and track lengths. Refresh them by downloading again and re-running the
steps below; they change a few times a year.

## tracks.csv

`src/gt7telem/course_ids.csv` from
https://github.com/ransh2014/gt7telemtrace (MIT, licence below), itself based
on `_data/db/course.csv` of https://github.com/ddm999/gt7info (MIT-0), with
the tracks added after May 2026 (SUGO, Autumn Ring and its variants). Those
carry provisional negative ids and `?` where a value is unknown; the app uses
only `ID`, `Name` and `Length`. Line ends converted to LF.
Names changed to those of the official list
https://www.gran-turismo.com/gb/gt7/tracklist/ (2026-12-18, 132 layouts, all
here; it has no ids). The two Special Stage Route X 400/1000 rows are not on
it and keep their names.

## cars.csv

`ID,Name`: `ID` is the game's car id, the telemetry `carCode`. Built from
`src/gt7telem/car_ids.csv` of gt7telemtrace (`ID,ShortName,Maker`) and
`_data/db/maker.csv` of ddm999/gt7info (maker id to name), as
`<maker> <short name>`. gt7telemtrace's list fixes the maker of the
Yangwang U9 Xtreme, which ddm999 gives as Xiaomi.
Rows sorted by name. Checked on 2026-12-18 against the official list
https://www.gran-turismo.com/it/gt7/carlist (587 cars, ids in the
`/carlist/id/car<ID>` links): every official car is here with the same id;
the 10 extra rows are special editions the official list leaves out.

## gt7telemtrace licence

MIT License

Copyright (c) 2026 Ransh

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.