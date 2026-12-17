import enum


class Platform(enum.StrEnum):
    ANDROID = "ANDROID"
    IOS = "IOS"


class MemberRole(enum.StrEnum):
    OWNER = "OWNER"
    MEMBER = "MEMBER"


class SplitType(enum.StrEnum):
    EQUAL = "EQUAL"
    RATIO = "RATIO"
    ITEMIZED = "ITEMIZED"


class ExpenseCategory(enum.StrEnum):
    GROCERIES = "GROCERIES"  # Market
    DINING = "DINING"  # Yeme içme
    HOUSING = "HOUSING"  # Kira ve ev
    BILLS = "BILLS"  # Faturalar
    TRANSPORT = "TRANSPORT"  # Ulaşım
    TRAVEL = "TRAVEL"  # Tatil
    LEISURE = "LEISURE"  # Eğlence
    OTHER = "OTHER"  # Diğer


class OcrEngine(enum.StrEnum):
    MLKIT = "MLKIT"
    TESSERACT = "TESSERACT"


class PaymentStatus(enum.StrEnum):
    PENDING = "PENDING"
    SUCCEEDED = "SUCCEEDED"
    FAILED = "FAILED"
