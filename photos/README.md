# Your own photos

Put real pictures here and the site shows them instead of the drawn ones.

1. Find the home's number. It is in the address bar when you open the home: `#property-7` is home 7.
2. Make a folder with that number: `photos/7/`
3. Save the pictures inside it with exactly these names (JPG only):

| File | Where it shows |
|---|---|
| `exterior.jpg` | The card picture and the first gallery photo |
| `living.jpg` | Living room |
| `bedroom.jpg` | Bedroom |
| `kitchen.jpg` | Kitchen |
| `bathroom.jpg` | Bathroom |
| `360.jpg` | The 360° tour. Must be one wide panorama, twice as wide as it is tall |

You can add only some of them. Anything missing keeps the drawn picture.

Keep each file under about 500 KB so pages load fast (1600 px wide is plenty; 4000 px wide for `360.jpg`).

Only use pictures you are allowed to use: your own photos, the owner's photos with permission, or images you generated yourself. Do not copy from property portals or stock sites with watermarks.

`PROMPTS.md` has a ready-made prompt for each of the 38 sample homes if you use an image generator.

## Inside pictures shared by all homes

You don't need pictures for every home. Put a few in `photos/shared/` and every home without its own picture uses them:

| Files | Used for |
|---|---|
| `living-1.jpg` to `living-4.jpg` | Living rooms |
| `bedroom-1.jpg` to `bedroom-4.jpg` | Bedrooms |
| `kitchen-1.jpg` to `kitchen-4.jpg` | Kitchens |
| `bathroom-1.jpg` to `bathroom-4.jpg` | Bathrooms |
| `360-living-1.jpg` (and `360-bedroom-1.jpg`, `360-kitchen-1.jpg`, `360-bathroom-1.jpg`) | The 360° tour of that room. Wide 2:1 panorama |

Start with 1 or 2 of each. Homes are spread across the ones you add. A file in a home's own folder (`photos/7/living.jpg`) always wins.

Also supported in `photos/shared/`: `dining-1.jpg` to `dining-4.jpg` and `pooja-1.jpg` to `pooja-4.jpg` (with `360-dining-1.jpg` and `360-pooja-1.jpg` for tours). The pooja room shows only in homes whose floor plan has one.

Also supported: `balcony-1.jpg` and `utility-1.jpg` (and `360-balcony-1.jpg`, `360-utility-1.jpg`) for the Balcony and Utility rooms.

## More exterior pictures

Add as many as you like in `photos/shared/`, named by type and a number 1 to 10: `apartment-2.jpg`, `villa-3.jpg`, `house-2.jpg`, `penthouse-2.jpg`. Each home picks one from its type, so more files means less repeating. Already used: apartment-1, villa-2, house-1, penthouse-1.
