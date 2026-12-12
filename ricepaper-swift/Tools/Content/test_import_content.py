import unittest
from import_content import parse_csv, parse_list


class ImportContentTests(unittest.TestCase):
    def test_bom_quotes_embedded_newlines_and_no_terminal_newline(self):
        entries = parse_csv('\ufeff語,ご,go,"word, speech",例,"A ""quoted""\nexample"')
        self.assertEqual(entries[0]['definition'], 'word, speech')
        self.assertEqual(entries[0]['englishSentence'], 'A "quoted"\nexample')

    def test_empty_records_and_invalid_fields(self):
        self.assertEqual(parse_csv('\n\r\n'), [])
        for text in ['a,b,c', 'a,b,c,d,e,', 'a,b,c,d,e,f\na,b,c,d,e,f']:
            with self.assertRaises(ValueError):
                parse_csv(text)

    def test_list_preserves_order_and_discards_bom_blanks_duplicates(self):
        self.assertEqual(parse_list('\ufeff一\r\n\n二\n一\n'), ['一', '二'])


if __name__ == '__main__':
    unittest.main()
