Трябва да се направи инсталатор на програми с име port
port search {software_name} - търсене на софтуер по име
port ignite on {software_name} - взима компилирания софтуер от /port , прави symlink в /us/bin , създава му service (service.{software_name}) и го стартира - това се нарича запалване на програма.
port ignite off {software_name} - спира service.{software_name} ; изтрива service.{software_name} ; премахва /usr/bin/{software_name} - това се нарича гасене на програма

Сега важно:
port ignite on {n} {software_name} - взима компилирания софтуер от /port , прави symlink в /usr/bin , създава му service (service.{software_name}) и го стартира за {n} часа. След този час го загася.

За да се случи това, всеки софтуер трябва да го има в наша собствена скрита файлова база. Примерно голям JSON, в който да има нещо такова:
{
    "softwares": [
        {
            "name": "joe-v2322",
            "alias": "joe",
            "version": "23.22",
            "date_updated": "2026.12.09",
            "size": "234MB"
        },
        {
            "name": "vim-v34",
            "alias": "vim",
            "version": "34",
            "date_updated": "2026.11.12",
            "size": "500MB"
        }
    ]
}
И друго - всеки софтуер трябва да го компилираме ръчно за нашата ОС

Още трябва да имаме друга структура:
{
    "ignited": [
        {
            "name": "joe-v2322",
            "ignit-off": "2026.12.09 10:45",
        },
        {
            "name": "vim-v34",
            "ignit-off": "2026.12.09 11:00",
        }
    ]
}
Ако компютърът се изгаси инцидентно, то при стартирането му, прочита ignited и гаси всички софтуери, които са с изтекъл срок. 

vim беше само пример. Всички програми, които досега са направени, остават без възможност да се гасят. Те са част от ядрото. Само тези, които са в /port ще се палят и гасят.
Ето ти първите програми за /oprt :
joe (https://sourceforge.net/projects/joe-editor/files/JOE%20sources/joe-4.8/joe-4.8.tar.gz/download)
Thunar (https://archive.xfce.org/src/xfce/thunar/)
Midnight Commander (https://ftp.osuosl.org/pub/midnightcommander/?C=N;O=D)
