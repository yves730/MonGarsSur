export interface City { id: string; name: string; slug: string; is_listed: boolean; accepts_requests: boolean }
export interface Neighborhood { id: string; city_id: string; name: string; slug: string; is_active: boolean }
export interface Category { id: string; label: string; slug: string; is_active: boolean }
export interface Catalog { cities: City[]; neighborhoods: Neighborhood[]; categories: Category[] }
export interface Artisan {
  id: string; slug: string; public_name: string; bio: string; experience_years: number | null;
  indicative_pricing: string | null; primary_category_id: string; primary_neighborhood_id: string;
  whatsapp_phone: string; identity_checked: boolean; professional_document_checked: boolean;
  sponsored: boolean; rating_avg: number | null; rating_count: number; photos: string[];
}
export interface ArtisanDetail extends Artisan {
  category_ids: string[]; neighborhood_ids: string[];
  reviews: { display_name: string; rating: number; published_comment: string; created_at: string }[];
}
