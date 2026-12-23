import { DiscoverPlaceDto } from './DiscoverDto';

function cloneDto(dto: DiscoverPlaceDto): DiscoverPlaceDto {
  const copy: DiscoverPlaceDto = {
    id: dto.id,
    name: dto.name,
    category: dto.category
  };
  if (dto.summary !== undefined) {
    copy.summary = dto.summary;
  }
  if (dto.distanceMeters !== undefined) {
    copy.distanceMeters = dto.distanceMeters;
  }
  if (dto.rating !== undefined) {
    copy.rating = dto.rating;
  }
  if (dto.hotRank !== undefined) {
    copy.hotRank = dto.hotRank;
  }
  if (dto.imageUrl !== undefined) {
    copy.imageUrl = dto.imageUrl;
  }
  if (dto.latitude !== undefined) {
    copy.latitude = dto.latitude;
  }
  if (dto.longitude !== undefined) {
    copy.longitude = dto.longitude;
  }
  return copy;
}

function hasFiniteNumber(value: number | undefined): boolean {
  return value !== undefined && Number.isFinite(value);
}

function compareCityHot(a: DiscoverPlaceDto, b: DiscoverPlaceDto): number {
  const aHasRating: boolean = hasFiniteNumber(a.rating);
  const bHasRating: boolean = hasFiniteNumber(b.rating);
  if (aHasRating && bHasRating) {
    const diff: number = (b.rating as number) - (a.rating as number);
    if (diff !== 0) {
      return diff;
    }
  } else if (aHasRating !== bHasRating) {
    return aHasRating ? -1 : 1;
  }

  const aHasDistance: boolean = hasFiniteNumber(a.distanceMeters);
  const bHasDistance: boolean = hasFiniteNumber(b.distanceMeters);
  if (aHasDistance && bHasDistance) {
    const diff: number = (a.distanceMeters as number) - (b.distanceMeters as number);
    if (diff !== 0) {
      return diff;
    }
  } else if (aHasDistance !== bHasDistance) {
    return aHasDistance ? -1 : 1;
  }

  if (a.id < b.id) {
    return -1;
  }
  if (a.id > b.id) {
    return 1;
  }
  return 0;
}

/**
 * 本城热门综合排序（纯函数）：rating 降序（缺省排后）→ distanceMeters 升序（缺省排后）→ id 升序；
 * 返回新数组与新 DTO，不修改入参，并按序写入 hotRank = 1..N。
 */
export function sortCityHot(items: DiscoverPlaceDto[]): DiscoverPlaceDto[] {
  const copies: DiscoverPlaceDto[] = items.map((item: DiscoverPlaceDto): DiscoverPlaceDto => cloneDto(item));
  copies.sort((a: DiscoverPlaceDto, b: DiscoverPlaceDto): number => compareCityHot(a, b));
  for (let i = 0; i < copies.length; i++) {
    copies[i].hotRank = i + 1;
  }
  return copies;
}
